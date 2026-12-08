import Foundation

enum LLMServiceError: LocalizedError {
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "URL endpoint non valido: \(url). Verifica l'indirizzo nelle Impostazioni."
        case .httpError(let code, let message):
            return "Errore server (HTTP \(code)): \(message)"
        case .emptyResponse:
            return "Il modello ha restituito una risposta vuota. Prova un altro modello FREE."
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
            trimmed = AppSettings.defaultCloudEndpoint
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        for suffix in ["/chat/completions", "/models"] {
            if trimmed.lowercased().hasSuffix(suffix) {
                trimmed = String(trimmed.dropLast(suffix.count))
            }
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }

        let lower = trimmed.lowercased()
        // Endpoints whose base path does NOT end with /v1
        if lower.contains("pollinations.ai") || lower.contains("/openai") || lower.contains("inference.ai.azure.com") {
            return trimmed
        }
        if !lower.hasSuffix("/v1") {
            trimmed += "/v1"
        }
        return trimmed
    }

    func rootURLWithoutV1(from raw: String) -> String {
        let base = normalizedBaseURL(from: raw)
        if base.lowercased().hasSuffix("/v1") {
            return String(base.dropLast(3))
        }
        return base
    }

    /// Resolves a model ID to a compatible ID for the target provider when needed
    private nonisolated static func resolveModelID(_ modelId: String, forEndpoint urlString: String) -> String {
        let lowerURL = urlString.lowercased()
        let lowerModel = modelId.lowercased()

        if lowerURL.contains("pollinations.ai") {
            if lowerModel.contains("coder") || lowerModel.contains("qwen") {
                return "qwen-coder"
            }
            if lowerModel.contains("r1") || lowerModel.contains("deepseek") {
                return "deepseek"
            }
            if lowerModel.contains("o3") || lowerModel.contains("o4") {
                return "openai-reasoning"
            }
            if lowerModel.contains("mini") || lowerModel.contains("nano") || lowerModel.contains("flash") || lowerModel.contains("haiku") {
                return "openai-fast"
            }
            if lowerModel.contains("mistral") || lowerModel.contains("codestral") {
                return "mistral"
            }
            if lowerModel.contains("llama") {
                return "llama"
            }
            if lowerModel.contains("claude") {
                return "claude-hybridspace"
            }
            if lowerModel.contains("gemini") {
                return "gemini"
            }
            return "openai"
        }

        if lowerURL.contains("openrouter.ai") && !lowerModel.contains("/") {
            if lowerModel.contains("qwen-2.5-coder") { return "qwen/qwen-2.5-coder-32b-instruct:free" }
            if lowerModel.contains("deepseek-r1") { return "deepseek/deepseek-r1:free" }
            if lowerModel.contains("deepseek-v3") { return "deepseek/deepseek-chat-v3-0324:free" }
            if lowerModel.contains("llama-3.3") { return "meta-llama/llama-3.3-70b-instruct:free" }
            if lowerModel.contains("gemini-2.0-flash") { return "google/gemini-2.0-flash-exp:free" }
        }

        return modelId
    }

    // MARK: - Fetch Models (syncs active provider + freellmapi.co/models catalog)

    func fetchModels(baseURL rawURL: String, apiKey: String) async throws -> (models: [AIModelInfo], latencyMs: Int) {
        let base = normalizedBaseURL(from: rawURL)
        let root = rootURLWithoutV1(from: rawURL)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        var candidateEndpoints = [
            "\(base)/models",
            "\(root)/models",
            AppSettings.freeModelsCatalogURL
        ]
        // Deduplicate while preserving order
        var uniqueEndpoints: [String] = []
        for ep in candidateEndpoints where !uniqueEndpoints.contains(ep) {
            uniqueEndpoints.append(ep)
        }

        var fetchedIds: [String] = []
        var measuredLatency: Int? = nil
        var lastError: Error = LLMServiceError.emptyResponse

        for endpoint in uniqueEndpoints {
            guard let url = URL(string: endpoint) else {
                lastError = LLMServiceError.invalidURL(endpoint)
                continue
            }

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.timeoutInterval = 12
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if !key.isEmpty && !endpoint.contains("freellmapi.co") {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }

            do {
                let start = Date()
                let (data, response) = try await URLSession.shared.data(for: request)
                let latency = max(1, Int(Date().timeIntervalSince(start) * 1000))

                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    continue
                }

                if measuredLatency == nil {
                    measuredLatency = latency
                }
                let ids = Self.parseModelIDs(from: data)
                fetchedIds.append(contentsOf: ids)
            } catch {
                lastError = error
            }
        }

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

        if let latency = measuredLatency {
            return (merged, latency)
        }

        // Even if remote /models is offline, return the built-in 22 FREE models catalog
        if !merged.isEmpty {
            return (merged, 1)
        }

        throw lastError
    }

    // MARK: - Stream Chat Completions with Automatic HTTP 405 Cloud Fallback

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
        let root = rootURLWithoutV1(from: rawURL)
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // Build ordered list of candidate chat/completions URLs.
                    // Note: freellmapi.co only serves GET /models (POST returns HTTP 405),
                    // so we automatically route inference to Pollinations OpenAI-compatible FREE gateway.
                    var candidateURLs: [String] = []
                    if base.lowercased().contains("freellmapi.co") {
                        candidateURLs = ["\(AppSettings.defaultCloudEndpoint)/chat/completions"]
                    } else {
                        candidateURLs = [
                            "\(base)/chat/completions",
                            "\(root)/chat/completions",
                            "\(AppSettings.defaultCloudEndpoint)/chat/completions"
                        ]
                    }

                    var uniqueCandidateURLs: [String] = []
                    for u in candidateURLs where !uniqueCandidateURLs.contains(u) {
                        uniqueCandidateURLs.append(u)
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

                    func buildRequest(for urlString: String, useStream: Bool) throws -> URLRequest {
                        guard let url = URL(string: urlString) else {
                            throw LLMServiceError.invalidURL(urlString)
                        }
                        let effectiveModel = Self.resolveModelID(modelId, forEndpoint: urlString)
                        let body: [String: Any] = [
                            "model": effectiveModel,
                            "messages": payloadMessages,
                            "temperature": temperature,
                            "max_tokens": maxTokens,
                            "stream": useStream
                        ]
                        let encodedBody = try JSONSerialization.data(withJSONObject: body)

                        var req = URLRequest(url: url)
                        req.httpMethod = "POST"
                        req.timeoutInterval = 120
                        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                        req.setValue(useStream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
                        if !cleanKey.isEmpty && !urlString.lowercased().contains("pollinations.ai") {
                            req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
                        }
                        req.httpBody = encodedBody
                        return req
                    }

                    if !stream {
                        var lastErr: Error = LLMServiceError.emptyResponse
                        for candidate in uniqueCandidateURLs {
                            let req = try buildRequest(for: candidate, useStream: false)
                            let (data, response) = try await URLSession.shared.data(for: req)
                            guard let http = response as? HTTPURLResponse else { continue }
                            if http.statusCode == 404 || http.statusCode == 405 {
                                lastErr = LLMServiceError.httpError(statusCode: http.statusCode, message: "Metodo non supportato su \(candidate)")
                                continue
                            }
                            if !(200...299).contains(http.statusCode) {
                                let errBody = String(data: data, encoding: .utf8) ?? "Errore sconosciuto"
                                throw LLMServiceError.httpError(statusCode: http.statusCode, message: errBody)
                            }
                            let parsed = Self.extractFullContent(from: data)
                            if !parsed.reasoning.isEmpty {
                                continuation.yield(.reasoning(parsed.reasoning))
                            }
                            if !parsed.content.isEmpty {
                                continuation.yield(.content(parsed.content))
                                continuation.yield(.finished)
                                continuation.finish()
                                return
                            }
                        }
                        throw lastErr
                    }

                    // Streaming mode with automatic fallback on HTTP 404/405
                    var activeBytes: URLSession.AsyncBytes? = nil
                    var activeResponse: HTTPURLResponse? = nil

                    for candidate in uniqueCandidateURLs {
                        let req = try buildRequest(for: candidate, useStream: true)
                        let (bytes, response) = try await URLSession.shared.bytes(for: req)
                        if let http = response as? HTTPURLResponse {
                            if (http.statusCode == 404 || http.statusCode == 405), candidate != uniqueCandidateURLs.last {
                                continue
                            }
                            activeBytes = bytes
                            activeResponse = http
                            break
                        }
                    }

                    guard let bytes = activeBytes, let http = activeResponse else {
                        throw LLMServiceError.emptyResponse
                    }

                    if !(200...299).contains(http.statusCode) {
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

    // MARK: - Flexible Models JSON Parser

    private nonisolated static func parseModelIDs(from data: Data) -> [String] {
        guard let rootObj = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        func extractIDs(from array: [Any]) -> [String] {
            var results: [String] = []
            for item in array {
                if let str = item as? String {
                    results.append(str)
                } else if let dict = item as? [String: Any] {
                    if let id = dict["id"] as? String {
                        results.append(id)
                    } else if let model = dict["model"] as? String {
                        results.append(model)
                    } else if let name = dict["name"] as? String {
                        results.append(name)
                    }
                }
            }
            return results
        }

        if let dict = rootObj as? [String: Any] {
            if let dataArr = dict["data"] as? [Any] {
                return extractIDs(from: dataArr)
            }
            if let modelsArr = dict["models"] as? [Any] {
                return extractIDs(from: modelsArr)
            }
            if let modelsDict = dict["models"] as? [String: Any] {
                return Array(modelsDict.keys).sorted()
            }
            let metaKeys: Set<String> = ["object", "status", "success", "message", "count", "total"]
            let keys = dict.keys.filter { !metaKeys.contains($0.lowercased()) }
            if !keys.isEmpty {
                return keys.sorted()
            }
        } else if let arr = rootObj as? [Any] {
            return extractIDs(from: arr)
        }

        return []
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
