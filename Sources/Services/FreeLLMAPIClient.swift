import Foundation

public enum FreeLLMAPIError: LocalizedError, Sendable {
    case invalidEndpoint(String)
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case allCandidatesFailed(lastError: String)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint(let url):
            return "URL server FreeLLMAPI non valido: \(url). Assicurati che termini con /v1."
        case .httpError(let code, let message):
            return "Errore HTTP \(code): \(message)"
        case .emptyResponse:
            return "Il modello ha restituito una risposta vuota."
        case .allCandidatesFailed(let lastError):
            return "Tutti i provider gratuiti selezionati hanno fallito. Ultimo errore: \(lastError)"
        }
    }
}

public struct StreamDeltaEvent: Sendable {
    public let textDelta: String
    public let resolvedModel: String
    public let resolvedProvider: String
}

private struct ChatCompletionRequestPayload: Encodable, Sendable {
    let model: String
    let messages: [WireMessage]
    let stream: Bool
    let temperature: Double
    let max_tokens: Int?
}

private struct WireMessage: Encodable, Sendable {
    let role: String
    let content: WireContent

    enum WireContent: Encodable, Sendable {
        case text(String)
        case parts([WireContentPart])

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let value):
                try container.encode(value)
            case .parts(let items):
                try container.encode(items)
            }
        }
    }
}

private struct WireContentPart: Encodable, Sendable {
    let type: String
    let text: String?
    let image_url: WireImageURL?
}

private struct WireImageURL: Encodable, Sendable {
    let url: String
}

private struct StreamChunkResponse: Decodable, Sendable {
    let model: String?
    let choices: [StreamChoice]?

    struct StreamChoice: Decodable, Sendable {
        let delta: StreamDelta?
        let message: StreamDelta?
    }

    struct StreamDelta: Decodable, Sendable {
        let content: String?
        let reasoning_content: String?
    }
}

private struct ModelsEndpointResponse: Decodable, Sendable {
    let data: [ModelEntry]

    struct ModelEntry: Decodable, Sendable {
        let id: String
        let owned_by: String?
    }
}

public actor FreeLLMAPIClient {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 180
        config.waitsForConnectivity = true
        self.session = URLSession(configuration: config)
    }

    public nonisolated static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "http://localhost:3000/v1"
        }
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            trimmed = "http://" + trimmed
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if !trimmed.hasSuffix("/v1") {
            trimmed += "/v1"
        }
        return trimmed
    }

    public func fetchLiveModels(baseURL rawBaseURL: String, apiKey: String) async throws -> (models: [LLMModelDescriptor], pingMs: Int) {
        let normalized = Self.normalizeBaseURL(rawBaseURL)
        guard let url = URL(string: "\(normalized)/models") else {
            throw FreeLLMAPIError.invalidEndpoint(normalized)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let start = ContinuousClock.now
        let (data, response) = try await session.data(for: request)
        let elapsed = start.duration(to: ContinuousClock.now)
        let pingMs = Int(elapsed.components.seconds * 1000) + Int(elapsed.components.attoseconds / 1_000_000_000_000_000)

        guard let http = response as? HTTPURLResponse else {
            throw FreeLLMAPIError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "Server error"
            throw FreeLLMAPIError.httpError(statusCode: http.statusCode, message: body)
        }

        let decoded = try JSONDecoder().decode(ModelsEndpointResponse.self, from: data)
        let mapped = decoded.data.map { entry in
            LLMModelDescriptor.infer(fromRawID: entry.id, ownedBy: entry.owned_by)
        }
        return (mapped, max(1, pingMs))
    }

    public func streamChatCompletion(
        baseURL rawBaseURL: String,
        apiKey: String,
        systemPrompt: String,
        history: [ChatMessage],
        candidateModels: [LLMModelDescriptor],
        temperature: Double = 0.65
    ) -> AsyncThrowingStream<StreamDeltaEvent, Error> {
        let normalized = Self.normalizeBaseURL(rawBaseURL)

        return AsyncThrowingStream { continuation in
            let task = Task {
                guard let url = URL(string: "\(normalized)/chat/completions") else {
                    continuation.finish(throwing: FreeLLMAPIError.invalidEndpoint(normalized))
                    return
                }

                let wireMessages = Self.buildWireMessages(systemPrompt: systemPrompt, history: history)
                let candidates = candidateModels.isEmpty ? Array(ModelCatalog.curatedFlagships.prefix(3)) : candidateModels
                var lastErrorText = "Nessun candidato disponibile"

                for candidate in candidates {
                    if Task.isCancelled { break }

                    do {
                        var request = URLRequest(url: url)
                        request.httpMethod = "POST"
                        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                        }

                        let payload = ChatCompletionRequestPayload(
                            model: candidate.id,
                            messages: wireMessages,
                            stream: true,
                            temperature: temperature,
                            max_tokens: nil
                        )
                        request.httpBody = try JSONEncoder().encode(payload)

                        let (bytes, response) = try await session.bytes(for: request)
                        guard let http = response as? HTTPURLResponse else {
                            throw FreeLLMAPIError.emptyResponse
                        }

                        guard (200...299).contains(http.statusCode) else {
                            var errorSnippet = ""
                            for try await line in bytes.lines {
                                errorSnippet += line
                                if errorSnippet.count > 280 { break }
                            }
                            lastErrorText = "HTTP \(http.statusCode) (\(candidate.displayName)): \(errorSnippet)"
                            continue
                        }

                        var emittedAnyToken = false
                        var inReasoningBlock = false
                        let decoder = JSONDecoder()

                        for try await rawLine in bytes.lines {
                            if Task.isCancelled { break }
                            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard line.hasPrefix("data:") else { continue }

                            let jsonPart = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                            if jsonPart == "[DONE]" {
                                break
                            }
                            guard let data = jsonPart.data(using: .utf8),
                                  let chunk = try? decoder.decode(StreamChunkResponse.self, from: data),
                                  let choice = chunk.choices?.first else {
                                continue
                            }

                            let deltaObj = choice.delta ?? choice.message
                            let effectiveModel = chunk.model ?? candidate.displayName

                            if let reasoning = deltaObj?.reasoning_content, !reasoning.isEmpty {
                                let prefix = inReasoningBlock ? "" : "> *Ragionamento:* "
                                inReasoningBlock = true
                                emittedAnyToken = true
                                continuation.yield(
                                    StreamDeltaEvent(
                                        textDelta: prefix + reasoning.replacingOccurrences(of: "\n", with: "\n> "),
                                        resolvedModel: effectiveModel,
                                        resolvedProvider: candidate.provider
                                    )
                                )
                            }

                            if let content = deltaObj?.content, !content.isEmpty {
                                let separator = inReasoningBlock ? "\n\n" : ""
                                inReasoningBlock = false
                                emittedAnyToken = true
                                continuation.yield(
                                    StreamDeltaEvent(
                                        textDelta: separator + content,
                                        resolvedModel: effectiveModel,
                                        resolvedProvider: candidate.provider
                                    )
                                )
                            }
                        }

                        if emittedAnyToken {
                            continuation.finish()
                            return
                        } else {
                            lastErrorText = "Stream vuoto da \(candidate.displayName)"
                        }
                    } catch {
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }
                        lastErrorText = error.localizedDescription
                        continue
                    }
                }

                continuation.finish(throwing: FreeLLMAPIError.allCandidatesFailed(lastError: lastErrorText))
            }

            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    private nonisolated static func buildWireMessages(systemPrompt: String, history: [ChatMessage]) -> [WireMessage] {
        var output: [WireMessage] = []
        let trimmedSys = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSys.isEmpty {
            output.append(WireMessage(role: "system", content: .text(trimmedSys)))
        }

        for msg in history where !msg.isStreaming {
            if msg.attachments.isEmpty {
                output.append(WireMessage(role: msg.role.rawValue, content: .text(msg.content)))
            } else {
                var parts: [WireContentPart] = []
                if !msg.content.isEmpty {
                    parts.append(WireContentPart(type: "text", text: msg.content, image_url: nil))
                }
                for attachment in msg.attachments {
                    if attachment.kind == .image {
                        parts.append(
                            WireContentPart(
                                type: "image_url",
                                text: nil,
                                image_url: WireImageURL(url: attachment.base64DataURL)
                            )
                        )
                    } else if let textDoc = String(data: attachment.data, encoding: .utf8) {
                        parts.append(
                            WireContentPart(
                                type: "text",
                                text: "\n[Allegato: \(attachment.filename)]\n\(textDoc)",
                                image_url: nil
                            )
                        )
                    }
                }
                output.append(WireMessage(role: msg.role.rawValue, content: .parts(parts)))
            }
        }
        return output
    }
}
