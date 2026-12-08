import Foundation

enum LLMServiceError: LocalizedError {
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "URL endpoint non valido: \(url). Verifica l'indirizzo di freellmapi nelle Impostazioni."
        case .httpError(let code, let message):
            return "Errore server (HTTP \(code)): \(message)"
        case .emptyResponse:
            return "Il modello ha restituito una risposta vuota. Prova a selezionare un altro modello su freellmapi."
        case .cancelled:
            return "Generazione interrotta."
        }
    }
}

enum LLMStreamDelta: Sendable {
    case content(String)
    case reasoning(String)
    case finished
}

struct LLMRequestMessage: Sendable {
    let role: String
    let text: String
    let imageBase64List: [String]
}

@MainActor
final class FreeLLMService {
    static let shared = FreeLLMService()
    private init() {}

    func normalizedBaseURL(from raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            trimmed = "http://localhost:3000/v1"
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if !trimmed.hasSuffix("/v1") {
            trimmed += "/v1"
        }
        return trimmed
    }

    // MARK: - Fetch Models from freellmapi (/v1/models)

    func fetchModels(baseURL rawURL: String, apiKey: String) async throws -> (models: [AIModelInfo], latencyMs: Int) {
        let base = normalizedBaseURL(from: rawURL)
        guard let url = URL(string: "\(base)/models") else {
            throw LLMServiceError.invalidURL(base)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let latency = Int(Date().timeIntervalSince(start) * 1000)

        guard let http = response as? HTTPURLResponse else {
            throw LLMServiceError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "Nessun dettaglio"
            throw LLMServiceError.httpError(statusCode: http.statusCode, message: bodyText)
        }

        struct ModelsListResponse: Decodable {
            struct ModelEntry: Decodable {
                let id: String
            }
            let data: [ModelEntry]?
        }

        let decoded = try JSONDecoder().decode(ModelsListResponse.self, from: data)
        let fetchedIds = decoded.data?.map(\.id) ?? []

        var merged: [AIModelInfo] = []
        var seen = Set<String>()

        for id in fetchedIds where !id.isEmpty {
            let lower = id.lowercased()
            if !seen.contains(lower) {
                seen.insert(lower)
                merged.append(AIModelInfo.infer(from: id))
            }
        }

        for curated in AIModelInfo.curatedCatalog {
            let lower = curated.id.lowercased()
            if !seen.contains(lower) {
                seen.insert(lower)
                merged.append(curated)
            }
        }

        return (merged, max(1, latency))
    }

    // MARK: - Stream Chat Completions (/v1/chat/completions)

    func streamCompletion(
        messages: [LLMRequestMessage],
        modelId: String,
        baseURL rawURL: String,
        apiKey: String,
        temperature: Double,
        maxTokens: Int,
        stream: Bool
    ) -> AsyncThrowingStream<LLMStreamDelta, Error> {
        let base = normalizedBaseURL(from: rawURL)
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let url = URL(string: "\(base)/chat/completions") else {
                        throw LLMServiceError.invalidURL(base)
                    }

                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 120
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue(stream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
                    if !cleanKey.isEmpty {
                        request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
                    } else {
                        request.setValue("Bearer freellmapi", forHTTPHeaderField: "Authorization")
                    }

                    let payloadMessages: [[String: Any]] = messages.map { msg in
                        if msg.imageBase64List.isEmpty {
                            return [
                                "role": msg.role,
                                "content": msg.text
                            ]
                        } else {
                            var parts: [[String: Any]] = [
                                ["type": "text", "text": msg.text]
                            ]
                            for b64 in msg.imageBase64List {
                                parts.append([
                                    "type": "image_url",
                                    "image_url": [
                                        "url": "data:image/jpeg;base64,\(b64)"
                                    ]
                                ])
                            }
                            return [
                                "role": msg.role,
                                "content": parts
                            ]
                        }
                    }

                    let body: [String: Any] = [
                        "model": modelId,
                        "messages": payloadMessages,
                        "temperature": temperature,
                        "max_tokens": maxTokens,
                        "stream": stream
                    ]

                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    if !stream {
                        let (data, response) = try await URLSession.shared.data(for: request)
                        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                            let errBody = String(data: data, encoding: .utf8) ?? "Errore sconosciuto"
                            throw LLMServiceError.httpError(statusCode: http.statusCode, message: errBody)
                        }
                        let parsed = Self.extractFullContent(from: data)
                        if !parsed.reasoning.isEmpty {
                            continuation.yield(.reasoning(parsed.reasoning))
                        }
                        if !parsed.content.isEmpty {
                            continuation.yield(.content(parsed.content))
                        } else {
                            throw LLMServiceError.emptyResponse
                        }
                        continuation.yield(.finished)
                        continuation.finish()
                        return
                    }

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                        var errorChunks: [UInt8] = []
                        for try await byte in bytes {
                            errorChunks.append(byte)
                            if errorChunks.count > 4096 { break }
                        }
                        let errMsg = String(bytes: errorChunks, encoding: .utf8) ?? "Errore HTTP \(http.statusCode)"
                        throw LLMServiceError.httpError(statusCode: http.statusCode, message: errMsg)
                    }

                    var insideThinkTag = false
                    var tagBuffer = ""
                    var nonSSEBuffer = ""
                    var emittedAnyToken = false

                    for try await line in bytes.lines {
                        if Task.isCancelled {
                            throw LLMServiceError.cancelled
                        }

                        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty { continue }

                        if trimmed.hasPrefix("data:") {
                            let dataPayload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                            if dataPayload == "[DONE]" {
                                break
                            }

                            guard let jsonData = dataPayload.data(using: .utf8),
                                  let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
                                continue
                            }

                            if let errorObj = json["error"] as? [String: Any],
                               let msg = errorObj["message"] as? String {
                                throw LLMServiceError.httpError(statusCode: 500, message: msg)
                            }

                            if let choices = json["choices"] as? [[String: Any]],
                               let first = choices.first {
                                if let delta = first["delta"] as? [String: Any] {
                                    if let reasoningChunk = delta["reasoning_content"] as? String, !reasoningChunk.isEmpty {
                                        emittedAnyToken = true
                                        continuation.yield(.reasoning(reasoningChunk))
                                    }
                                    if let contentChunk = delta["content"] as? String, !contentChunk.isEmpty {
                                        emittedAnyToken = true
                                        Self.routeThinkTags(
                                            chunk: contentChunk,
                                            insideThink: &insideThinkTag,
                                            buffer: &tagBuffer,
                                            continuation: continuation
                                        )
                                    }
                                } else if let messageObj = first["message"] as? [String: Any],
                                          let fullContent = messageObj["content"] as? String, !fullContent.isEmpty {
                                    emittedAnyToken = true
                                    continuation.yield(.content(fullContent))
                                }
                            }
                        } else {
                            nonSSEBuffer += trimmed
                        }
                    }

                    if !tagBuffer.isEmpty {
                        if insideThinkTag {
                            continuation.yield(.reasoning(tagBuffer))
                        } else {
                            continuation.yield(.content(tagBuffer))
                        }
                    }

                    if !emittedAnyToken, let fallbackData = nonSSEBuffer.data(using: .utf8) {
                        let parsed = Self.extractFullContent(from: fallbackData)
                        if !parsed.reasoning.isEmpty {
                            continuation.yield(.reasoning(parsed.reasoning))
                        }
                        if !parsed.content.isEmpty {
                            emittedAnyToken = true
                            continuation.yield(.content(parsed.content))
                        }
                    }

                    if !emittedAnyToken {
                        throw LLMServiceError.emptyResponse
                    }

                    continuation.yield(.finished)
                    continuation.finish()
                } catch {
                    if Task.isCancelled {
                        continuation.finish(throwing: LLMServiceError.cancelled)
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Auto-Title Generator

    func generateChatTitle(
        firstUserMessage: String,
        assistantReply: String,
        modelId: String,
        baseURL: String,
        apiKey: String
    ) async -> String? {
        let prompt = """
        Genera un titolo brevissimo (massimo 4 parole, senza virgolette, senza punteggiatura finale) nella stessa lingua di questa conversazione:
        Utente: \(String(firstUserMessage.prefix(300)))
        Assistente: \(String(assistantReply.prefix(300)))
        """

        let messages = [
            LLMRequestMessage(role: "user", text: prompt, imageBase64List: [])
        ]

        var collected = ""
        do {
            for try await delta in streamCompletion(
                messages: messages,
                modelId: modelId,
                baseURL: baseURL,
                apiKey: apiKey,
                temperature: 0.3,
                maxTokens: 24,
                stream: false
            ) {
                if case .content(let text) = delta {
                    collected += text
                }
            }
            let clean = collected
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\"", with: "")
            return clean.isEmpty ? nil : String(clean.prefix(48))
        } catch {
            return nil
        }
    }

    // MARK: - Helpers

    private nonisolated static func routeThinkTags(
        chunk: String,
        insideThink: inout Bool,
        buffer: inout String,
        continuation: AsyncThrowingStream<LLMStreamDelta, Error>.Continuation
    ) {
        buffer += chunk

        while true {
            if !insideThink {
                if let startRange = buffer.range(of: "<think>") {
                    let before = String(buffer[..<startRange.lowerBound])
                    if !before.isEmpty {
                        continuation.yield(.content(before))
                    }
                    buffer = String(buffer[startRange.upperBound...])
                    insideThink = true
                } else {
                    if buffer.count > 8 {
                        let safeEnd = buffer.index(buffer.endIndex, offsetBy: -8)
                        let safeText = String(buffer[..<safeEnd])
                        if !safeText.isEmpty {
                            continuation.yield(.content(safeText))
                        }
                        buffer = String(buffer[safeEnd...])
                    }
                    break
                }
            } else {
                if let endRange = buffer.range(of: "</think>") {
                    let thought = String(buffer[..<endRange.lowerBound])
                    if !thought.isEmpty {
                        continuation.yield(.reasoning(thought))
                    }
                    buffer = String(buffer[endRange.upperBound...])
                    insideThink = false
                } else {
                    if buffer.count > 9 {
                        let safeEnd = buffer.index(buffer.endIndex, offsetBy: -9)
                        let safeThought = String(buffer[..<safeEnd])
                        if !safeThought.isEmpty {
                            continuation.yield(.reasoning(safeThought))
                        }
                        buffer = String(buffer[safeEnd...])
                    }
                    break
                }
            }
        }
    }

    private nonisolated static func extractFullContent(from data: Data) -> (content: String, reasoning: String) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any] else {
            return ("", "")
        }

        let rawContent = message["content"] as? String ?? ""
        let explicitReasoning = message["reasoning_content"] as? String ?? ""

        if let start = rawContent.range(of: "<think>"),
           let end = rawContent.range(of: "</think>"),
           start.upperBound <= end.lowerBound {
            let thought = String(rawContent[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            var clean = rawContent
            clean.removeSubrange(start.lowerBound..<end.upperBound)
            return (clean.trimmingCharacters(in: .whitespacesAndNewlines), thought)
        }

        return (rawContent, explicitReasoning)
    }
}
