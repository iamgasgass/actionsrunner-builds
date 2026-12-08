import Foundation

enum LLMServiceError: LocalizedError {
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case unreachableLocalhost
    case emptyResponse
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "URL endpoint non valido: \(url). Verifica l'indirizzo nelle Impostazioni."
        case .unreachableLocalhost:
            return "Impossibile raggiungere localhost:3001. Su iPhone fisico 'localhost' punta al telefono stesso: inserisci l'IP Wi-Fi del tuo Mac (es. http://192.168.1.x:3001/v1) oppure seleziona un preset cloud (OpenRouter, Google AI Studio, Groq) nelle Impostazioni."
        case .httpError(let code, let message):
            if code == 429 {
                return "Limite rate-limit raggiunto (HTTP 429). Il router FreeLLMAPI o il provider riproverà a breve; puoi anche cambiare modello nel selettore."
            }
            if code == 402 {
                return "Limite token del piano gratuito raggiunto (HTTP 402). Abbassa Max Token Risposta a 2.048 nelle Impostazioni o scegli un altro modello FREE."
            }
            if code == 401 || code == 403 {
                return "Autenticazione richiesta (HTTP \(code)). Inserisci la tua chiave FreeLLMAPI o la API key gratuita del provider nelle Impostazioni."
            }
            return "Errore server (HTTP \(code)): \(message)"
        case .emptyResponse:
            return "Il modello ha restituito una risposta vuota. Prova un altro modello del catalogo FreeLLMAPI."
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

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 6
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpAdditionalHeaders = [
            "HTTP-Referer": "https://freellmapi.co",
            "X-Title": "LiquidGPT iOS"
        ]
        self.session = URLSession(configuration: config)
    }

    func normalizedBaseURL(from raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            trimmed = AppSettings.defaultRouterEndpoint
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
        if lower.contains("/openai") || lower.contains("inference.ai.azure.com") {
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

    private nonisolated static func effectiveMaxTokens(_ requested: Int, forEndpoint urlString: String) -> Int {
        let lowerURL = urlString.lowercased()
        if lowerURL.contains("openrouter.ai") {
            return min(max(256, requested), 3600)
        }
        return requested
    }

    private nonisolated static func mapNetworkError(_ error: Error, endpoint: String) -> Error {
        if let urlErr = error as? URLError,
           (urlErr.code == .cannotConnectToHost || urlErr.code == .timedOut || urlErr.code == .cannotFindHost),
           (endpoint.lowercased().contains("localhost") || endpoint.contains("127.0.0.1")) {
            return LLMServiceError.unreachableLocalhost
        }
        return error
    }

    // MARK: - Fetch Models

    func fetchModels(baseURL rawURL: String, apiKey: String) async throws -> (models: [AIModelInfo], latencyMs: Int) {
        let base = normalizedBaseURL(from: rawURL)
        let root = rootURLWithoutV1(from: rawURL)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        var uniqueEndpoints: [String] = []
        for ep in ["\(base)/models", "\(root)/models"] where !uniqueEndpoints.contains(ep) {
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
            request.timeoutInterval = 10
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if !key.isEmpty {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }

            do {
                let start = Date()
                let (data, response) = try await session.data(for: request)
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
                lastError = Self.mapNetworkError(error, endpoint: endpoint)
            }
        }

        // Load full 436-model catalog asynchronously off-main-thread
        var merged = await AIModelInfo.loadFullCatalogAsync()
        var seen = Set(merged.map { $0.id.lowercased() })

        for id in fetchedIds where !id.isEmpty {
            let lower = id.lowercased()
            if !seen.contains(lower) {
                seen.insert(lower)
                merged.insert(AIModelInfo.infer(from: id), at: 0)
            }
        }

        if let latency = measuredLatency {
            return (merged, latency)
        }

        if !merged.isEmpty {
            return (merged, 1)
        }

        throw lastError
    }

    // MARK: - Stream Chat Completions with Automatic Retry (429) & Fallback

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
        let activeSession = self.session

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var uniqueCandidateURLs: [String] = []
                    for u in ["\(base)/chat/completions", "\(root)/chat/completions"] where !uniqueCandidateURLs.contains(u) {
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

                    func buildRequest(for urlString: String, useStream: Bool, overrideModel: String? = nil, overrideTokens: Int? = nil) throws -> URLRequest {
                        guard let url = URL(string: urlString) else {
                            throw LLMServiceError.invalidURL(urlString)
                        }
                        let effectiveModel = overrideModel ?? modelId
                        let safeTokens = overrideTokens ?? Self.effectiveMaxTokens(maxTokens, forEndpoint: urlString)

                        let body: [String: Any] = [
                            "model": effectiveModel,
                            "messages": payloadMessages,
                            "temperature": temperature,
                            "max_tokens": safeTokens,
                            "stream": useStream
                        ]
                        let encodedBody = try JSONSerialization.data(withJSONObject: body)

                        var req = URLRequest(url: url)
                        req.httpMethod = "POST"
                        req.timeoutInterval = 120
                        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                        req.setValue(useStream ? "text/event-stream" : "application/json", forHTTPHeaderField: "Accept")
                        if !cleanKey.isEmpty {
                            req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
                        }
                        req.httpBody = encodedBody
                        return req
                    }

                    if !stream {
                        var lastErr: Error = LLMServiceError.emptyResponse
                        for candidate in uniqueCandidateURLs {
                            for attempt in 0..<3 {
                                if Task.isCancelled { throw LLMServiceError.cancelled }
                                let req = try buildRequest(for: candidate, useStream: false)
                                let data: Data
                                let response: URLResponse
                                do {
                                    (data, response) = try await activeSession.data(for: req)
                                } catch {
                                    throw Self.mapNetworkError(error, endpoint: candidate)
                                }
                                guard let http = response as? HTTPURLResponse else { continue }

                                if http.statusCode == 429 && attempt < 2 {
                                    try await Task.sleep(nanoseconds: UInt64((attempt + 1) * 2_000_000_000))
                                    continue
                                }

                                if (http.statusCode == 402 || http.statusCode == 404) && candidate.lowercased().contains("openrouter.ai") {
                                    let safeReq = try buildRequest(for: candidate, useStream: false, overrideModel: "openrouter/free", overrideTokens: 2048)
                                    let (safeData, safeResp) = try await activeSession.data(for: safeReq)
                                    if let safeHTTP = safeResp as? HTTPURLResponse, (200...299).contains(safeHTTP.statusCode) {
                                        let parsed = Self.extractFullContent(from: safeData)
                                        if !parsed.reasoning.isEmpty { continuation.yield(.reasoning(parsed.reasoning)) }
                                        if !parsed.content.isEmpty {
                                            continuation.yield(.content(parsed.content))
                                            continuation.yield(.finished)
                                            continuation.finish()
                                            return
                                        }
                                    }
                                }

                                if (http.statusCode == 404 || http.statusCode == 405), candidate != uniqueCandidateURLs.last {
                                    lastErr = LLMServiceError.httpError(statusCode: http.statusCode, message: "Endpoint non disponibile")
                                    break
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
                                break
                            }
                        }
                        throw lastErr
                    }

                    // Streaming mode with automatic 429 backoff retry & OpenRouter 402/404 safety fallback
                    var activeBytes: URLSession.AsyncBytes? = nil
                    var activeResponse: HTTPURLResponse? = nil

                    outerLoop: for candidate in uniqueCandidateURLs {
                        for attempt in 0..<3 {
                            if Task.isCancelled { throw LLMServiceError.cancelled }
                            let req = try buildRequest(for: candidate, useStream: true)
                            let bytes: URLSession.AsyncBytes
                            let response: URLResponse
                            do {
                                (bytes, response) = try await activeSession.bytes(for: req)
                            } catch {
                                throw Self.mapNetworkError(error, endpoint: candidate)
                            }
                            guard let http = response as? HTTPURLResponse else { continue }

                            if http.statusCode == 429 && attempt < 2 {
                                try await Task.sleep(nanoseconds: UInt64((attempt + 1) * 2_000_000_000))
                                continue
                            }

                            if (http.statusCode == 402 || http.statusCode == 404) && candidate.lowercased().contains("openrouter.ai") {
                                let safeReq = try buildRequest(for: candidate, useStream: true, overrideModel: "openrouter/free", overrideTokens: 2048)
                                let (safeBytes, safeResp) = try await activeSession.bytes(for: safeReq)
                                if let safeHTTP = safeResp as? HTTPURLResponse {
                                    activeBytes = safeBytes
                                    activeResponse = safeHTTP
                                    break outerLoop
                                }
                            }

                            if (http.statusCode == 404 || http.statusCode == 405), candidate != uniqueCandidateURLs.last {
                                break
                            }

                            activeBytes = bytes
                            activeResponse = http
                            break outerLoop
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
