import Foundation

enum LLMServiceError: LocalizedError {
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case unreachableLocalhost
    case unsupportedClassicVision
    case noAvailableModels
    case emptyResponse
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url):
            return "URL endpoint non valido: \(url). Verifica l'indirizzo nelle Impostazioni."
        case .unreachableLocalhost:
            return "Impossibile raggiungere localhost:3001. Su iPhone fisico 'localhost' punta al telefono stesso: inserisci l'IP Wi-Fi del computer che ospita FreeLLMAPI (es. http://192.168.1.x:3001/v1) oppure seleziona un endpoint cloud nelle Impostazioni."
        case .unsupportedClassicVision:
            return "La Classic API Zero-Key attualmente espone un modello solo testo. Per inviare immagini, configura un provider multimodale con la relativa API key."
        case .noAvailableModels:
            return "L'endpoint è raggiungibile, ma non ha restituito modelli utilizzabili. Verifica URL, API key, permessi dell'account e configurazione dei provider; per FreeLLMAPI controlla che almeno un provider sia pronto nella catena di fallback. Poi aggiorna l'elenco."
        case .httpError(let code, let message):
            if code == 429 {
                return "Limite temporaneo HTTP 429 raggiunto. Attendi prima di riprovare; con Classic API Zero-Key può essere necessario attendere almeno 15 secondi tra le richieste."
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

    nonisolated static func isClassicEndpoint(_ rawURL: String) -> Bool {
        guard let components = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.host?.lowercased() == "text.pollinations.ai" else {
            return false
        }
        return components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == "openai"
    }

    nonisolated static func isClassicZeroKeyEndpoint(_ rawURL: String, apiKey: String) -> Bool {
        isClassicEndpoint(rawURL) && apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    nonisolated static func isPollinationsGenEndpoint(_ rawURL: String) -> Bool {
        URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() == "gen.pollinations.ai"
    }

    nonisolated static func isOpenRouterEndpoint(_ rawURL: String) -> Bool {
        URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() == "openrouter.ai"
    }

    nonisolated static func isFreeLLMAPIEndpoint(_ rawURL: String, apiKey: String) -> Bool {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let host = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
        let port = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines))?.port
        return port == 3001 || key.hasPrefix("freellmapi-") || host.contains("freellmapi")
    }

    private nonisolated static func modelsURL(_ endpoint: String, onlyAvailable: Bool) -> String {
        guard onlyAvailable, var components = URLComponents(string: endpoint) else { return endpoint }
        var items = components.queryItems ?? []
        items.removeAll { $0.name.lowercased() == "available" }
        items.append(URLQueryItem(name: "available", value: "true"))
        components.queryItems = items
        return components.url?.absoluteString ?? endpoint
    }

    private nonisolated static func classicModelsURL(from rawURL: String) -> String? {
        guard var components = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              isClassicEndpoint(rawURL) else {
            return nil
        }
        components.path = "/models"
        components.query = nil
        components.fragment = nil
        return components.url?.absoluteString
    }

    private nonisolated static func modelIDForRequest(
        selectedModelID: String,
        baseURL: String,
        apiKey: String
    ) -> String {
        // Classic's live model list is authoritative. The public endpoint currently
        // exposes openai-fast only, so never send a stale catalogue model ID here.
        if isClassicEndpoint(baseURL) {
            // The public Classic /models endpoint exposes openai-fast only. Do not
            // forward a stale catalogue ID such as claude-haiku-4.5 to this backend.
            return "openai-fast"
        }
        return selectedModelID
    }

    private nonisolated static func liveProviderLabel(baseURL: String, isFreeLLMAPI: Bool) -> String {
        if isClassicEndpoint(baseURL) { return "Classic API • Zero-Key" }
        if isPollinationsGenEndpoint(baseURL) { return "Pollinations Gen • Live" }
        if isFreeLLMAPI { return "FreeLLMAPI • Ready" }
        if isOpenRouterEndpoint(baseURL) { return "OpenRouter • Free" }
        let host = URLComponents(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
        if host.contains("generativelanguage.googleapis.com") { return "Google AI Studio • Live" }
        if host.contains("groq.com") { return "Groq • Live" }
        if host.contains("nvidia.com") { return "NVIDIA NIM • Live" }
        if host.contains("mistral.ai") { return "Mistral • Live" }
        return host.isEmpty ? "Provider configurato • Live" : "\(host) • Live"
    }

    func makeLocalChatTitle(from userMessage: String) -> String {
        let firstLine = userMessage
            .components(separatedBy: .newlines)
            .first ?? userMessage
        let withoutMarkdown = firstLine
            .replacingOccurrences(of: #"^\s{0,3}#{1,6}\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
        let normalized = withoutMarkdown
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sentence = normalized.split(whereSeparator: { ".!?".contains($0) }).first.map(String.init) ?? normalized
        let words = sentence.split(whereSeparator: { $0.isWhitespace })
        let title = words.prefix(6).joined(separator: " ")
        guard !title.isEmpty else { return "Nuova chat" }
        if title.count > 48 {
            return String(title.prefix(45)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return title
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
        if Self.isClassicEndpoint(trimmed) || lower.contains("inference.ai.azure.com") {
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
        let isClassic = Self.isClassicEndpoint(rawURL)
        let isFreeLLMAPI = Self.isFreeLLMAPIEndpoint(rawURL, apiKey: key)
        let isOpenRouter = Self.isOpenRouterEndpoint(rawURL)
        let liveProvider = Self.liveProviderLabel(baseURL: rawURL, isFreeLLMAPI: isFreeLLMAPI)

        var uniqueEndpoints: [String] = []
        if isClassic {
            if let modelsURL = Self.classicModelsURL(from: rawURL) {
                uniqueEndpoints.append(modelsURL)
            }
        } else {
            let candidates = ["\(base)/models", "\(root)/models"]
            for candidate in candidates {
                let endpoint = Self.modelsURL(candidate, onlyAvailable: isFreeLLMAPI)
                if !uniqueEndpoints.contains(endpoint) { uniqueEndpoints.append(endpoint) }
            }
        }

        guard !uniqueEndpoints.isEmpty else {
            throw LLMServiceError.invalidURL(rawURL)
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
            request.timeoutInterval = 15
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if !key.isEmpty {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }

            do {
                let start = Date()
                let (data, response) = try await session.data(for: request)
                let latency = max(1, Int(Date().timeIntervalSince(start) * 1000))

                guard let http = response as? HTTPURLResponse else {
                    lastError = LLMServiceError.emptyResponse
                    continue
                }
                guard (200...299).contains(http.statusCode) else {
                    let body = String(data: data, encoding: .utf8) ?? "Risposta server non valida"
                    lastError = LLMServiceError.httpError(statusCode: http.statusCode, message: body)
                    // Authentication and permission errors are authoritative; trying
                    // a legacy root path afterwards could hide a useful 401/403 as 404.
                    if http.statusCode == 401 || http.statusCode == 403 {
                        break
                    }
                    continue
                }

                if measuredLatency == nil {
                    measuredLatency = latency
                }
                let parsedIDs = Self.parseModelIDs(from: data)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let usableIDs = isOpenRouter
                    ? parsedIDs.filter { $0.lowercased() == "openrouter/free" || $0.lowercased().hasSuffix(":free") }
                    : parsedIDs
                if isOpenRouter && !parsedIDs.isEmpty {
                    // The model catalog may contain paid models only, while the
                    // official openrouter/free router remains valid. Add the router
                    // only after a successful, non-empty live catalog response.
                    fetchedIds.append("openrouter/free")
                    fetchedIds.append(contentsOf: usableIDs)
                    // Prefer the canonical /v1/models response and avoid mixing it
                    // with a possibly unrelated legacy /models endpoint.
                    break
                }
                if !usableIDs.isEmpty {
                    fetchedIds.append(contentsOf: usableIDs)
                    // Prefer the canonical /v1/models response and avoid mixing it
                    // with a possibly unrelated legacy /models endpoint.
                    break
                }
                lastError = LLMServiceError.noAvailableModels
            } catch {
                lastError = Self.mapNetworkError(error, endpoint: endpoint)
            }
        }

        // Only a successful HTTP response marks the endpoint as reachable. Do not
        // return success merely because the bundled catalogue was loaded locally.
        guard let latency = measuredLatency else {
            throw lastError
        }

        guard !fetchedIds.isEmpty else {
            throw LLMServiceError.noAvailableModels
        }

        // The bundled 436-entry catalogue is metadata only, never proof that the
        // configured backend can run a model. Build the picker from live endpoint IDs
        // for every provider, including Classic. FreeLLMAPI is queried with
        // ?available=true so models without a ready key are not offered.
        let localCatalog = await AIModelInfo.loadFullCatalogAsync()
        var remoteIDs = Array(NSOrderedSet(array: fetchedIds.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }))
            .compactMap { $0 as? String }
            .filter { !$0.isEmpty }
        if isOpenRouter && !remoteIDs.contains(where: { $0.lowercased() == "openrouter/free" }) {
            // Official OpenRouter router alias: it chooses a free model at request
            // time, so include it even though it may not be a catalog entry.
            remoteIDs.insert("openrouter/free", at: 0)
        }
        let localByID = Dictionary(uniqueKeysWithValues: localCatalog.map { ($0.id.lowercased(), $0) })
        let liveModels = remoteIDs.map { id in
            if let local = localByID[id.lowercased()] {
                return local
            }
            if isOpenRouter && id.lowercased() == "openrouter/free" {
                return AIModelInfo(
                    id: id,
                    name: "Free Auto",
                    provider: "OpenRouter • Free",
                    category: .flagship,
                    description: "Instrada automaticamente ogni richiesta verso un modello gratuito disponibile. I limiti gratuiti e i modelli candidati sono gestiti da OpenRouter.",
                    contextWindow: "Provider managed",
                    supportsTools: false,
                    isFeatured: true
                )
            }
            if isClassic && id.lowercased() == "openai-fast" {
                return AIModelInfo(
                    id: id,
                    name: "OpenAI Fast",
                    provider: "Classic API • Zero-Key",
                    category: .flagship,
                    description: "Unico modello pubblicato dall'endpoint Classic anonimo. Solo testo; le selezioni Claude/Gemini/DeepSeek del catalogo statico non vengono eseguite da questo backend.",
                    contextWindow: "Provider managed",
                    supportsTools: true,
                    isFeatured: true
                )
            }
            return AIModelInfo.infer(from: id, provider: liveProvider)
        }
        return (liveModels, latency)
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
        let isClassic = Self.isClassicEndpoint(rawURL)
        let isClassicZeroKey = Self.isClassicZeroKeyEndpoint(rawURL, apiKey: cleanKey)
        let activeSession = self.session

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if isClassic && messages.contains(where: { !$0.imageBase64List.isEmpty }) {
                        throw LLMServiceError.unsupportedClassicVision
                    }

                    var uniqueCandidateURLs: [String] = []
                    if isClassic {
                        uniqueCandidateURLs = [base]
                    } else {
                        for u in ["\(base)/chat/completions", "\(root)/chat/completions"] where !uniqueCandidateURLs.contains(u) {
                            uniqueCandidateURLs.append(u)
                        }
                    }
                    let maxAttempts = isClassicZeroKey ? 1 : 3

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
                        let effectiveModel = overrideModel ?? Self.modelIDForRequest(
                            selectedModelID: modelId,
                            baseURL: rawURL,
                            apiKey: cleanKey
                        )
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
                            for attempt in 0..<maxAttempts {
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

                                if http.statusCode == 429 && attempt < maxAttempts - 1 {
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

                    // Classic anonymous requests are deliberately not retried on 429;
                    // a second automatic request would worsen the per-IP rate limit.
                    // Other providers retain their bounded retry & OpenRouter fallback.
                    var activeBytes: URLSession.AsyncBytes? = nil
                    var activeResponse: HTTPURLResponse? = nil

                    outerLoop: for candidate in uniqueCandidateURLs {
                        for attempt in 0..<maxAttempts {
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

                            if http.statusCode == 429 && attempt < maxAttempts - 1 {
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
