import Foundation
import SwiftData
import SwiftUI

enum MessageRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

enum MessageFeedback: String, Codable, Sendable {
    case positive
    case negative
}

@Model
final class ChatThread {
    var id: UUID = UUID()
    var title: String = "Nuova chat"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isPinned: Bool = false
    var modelId: String = "gemini-3.8-flash"

    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.thread)
    var messages: [ChatMessage] = []

    init(
        id: UUID = UUID(),
        title: String = "Nuova chat",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        modelId: String = "gemini-3.8-flash"
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.modelId = modelId
    }

    var sortedMessages: [ChatMessage] {
        messages.sorted { $0.createdAt < $1.createdAt }
    }
}


struct ChatFileAttachment: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let fileName: String
    let relativePath: String
    let mimeType: String

    init(
        id: UUID = UUID(),
        fileName: String,
        relativePath: String,
        mimeType: String = "application/octet-stream"
    ) {
        self.id = id
        self.fileName = fileName
        self.relativePath = relativePath
        self.mimeType = mimeType
    }
}

@Model
final class ChatMessage {
    var id: UUID = UUID()
    var roleRaw: String = MessageRole.user.rawValue
    var content: String = ""
    var reasoningContent: String = ""
    var thinkingDurationSeconds: Double = 0
    var createdAt: Date = Date()
    var modelId: String = ""
    var attachmentNames: [String] = []
    var imageBase64List: [String] = []
    // JSON keeps chat file metadata backward-compatible with existing SwiftData stores.
    var fileAttachmentsJSON: String = "[]"
    var feedbackRaw: String? = nil
    var isError: Bool = false
    var thread: ChatThread?

    init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        reasoningContent: String = "",
        thinkingDurationSeconds: Double = 0,
        createdAt: Date = Date(),
        modelId: String = "",
        attachmentNames: [String] = [],
        imageBase64List: [String] = [],
        fileAttachments: [ChatFileAttachment] = [],
        feedback: MessageFeedback? = nil,
        isError: Bool = false,
        thread: ChatThread? = nil
    ) {
        self.id = id
        self.roleRaw = role.rawValue
        self.content = content
        self.reasoningContent = reasoningContent
        self.thinkingDurationSeconds = thinkingDurationSeconds
        self.createdAt = createdAt
        self.modelId = modelId
        self.attachmentNames = attachmentNames
        self.imageBase64List = imageBase64List
        self.fileAttachmentsJSON = Self.encodeFileAttachments(fileAttachments)
        self.feedbackRaw = feedback?.rawValue
        self.isError = isError
        self.thread = thread
    }

    var role: MessageRole {
        get { MessageRole(rawValue: roleRaw) ?? .user }
        set { roleRaw = newValue.rawValue }
    }

    var fileAttachments: [ChatFileAttachment] {
        get {
            guard let data = fileAttachmentsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([ChatFileAttachment].self, from: data) else {
                return []
            }
            return decoded
        }
        set { fileAttachmentsJSON = Self.encodeFileAttachments(newValue) }
    }

    var feedback: MessageFeedback? {
        get { feedbackRaw.flatMap(MessageFeedback.init(rawValue:)) }
        set { feedbackRaw = newValue?.rawValue }
    }

    private static func encodeFileAttachments(_ attachments: [ChatFileAttachment]) -> String {
        guard let data = try? JSONEncoder().encode(attachments),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }
}

enum ModelCategory: String, CaseIterable, Codable, Sendable {
    case coding = "Coding & Artifacts"
    case flagship = "Flagship"
    case reasoning = "Ragionamento"
    case multimodal = "Multimodale & Audio"
    case openSource = "Open Source & Search"
}

struct AIModelInfo: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let provider: String
    let category: ModelCategory
    let description: String
    let contextWindow: String
    let supportsVision: Bool
    let supportsReasoning: Bool
    let supportsTools: Bool
    let supportsAudio: Bool
    let isFeatured: Bool
    let searchIndex: String

    enum CodingKeys: String, CodingKey {
        case id, name, provider, category, description, contextWindow
        case supportsVision, supportsReasoning, supportsTools, supportsAudio, isFeatured
    }

    init(
        id: String,
        name: String,
        provider: String,
        category: ModelCategory,
        description: String,
        contextWindow: String,
        supportsVision: Bool = false,
        supportsReasoning: Bool = false,
        supportsTools: Bool = false,
        supportsAudio: Bool = false,
        isFeatured: Bool = false
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.category = category
        self.description = description
        self.contextWindow = contextWindow
        self.supportsVision = supportsVision
        self.supportsReasoning = supportsReasoning
        self.supportsTools = supportsTools
        self.supportsAudio = supportsAudio
        self.isFeatured = isFeatured
        self.searchIndex = "\(name) \(id) \(provider) \(description)".lowercased()
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        let name = try c.decode(String.self, forKey: .name)
        let provider = try c.decode(String.self, forKey: .provider)
        let rawCat = try c.decode(String.self, forKey: .category)
        let category: ModelCategory
        switch rawCat {
        case "coding", ModelCategory.coding.rawValue:
            category = .coding
        case "flagship", ModelCategory.flagship.rawValue:
            category = .flagship
        case "reasoning", ModelCategory.reasoning.rawValue:
            category = .reasoning
        case "multimodal", ModelCategory.multimodal.rawValue:
            category = .multimodal
        default:
            category = .openSource
        }
        let description = try c.decode(String.self, forKey: .description)
        let contextWindow = try c.decodeIfPresent(String.self, forKey: .contextWindow) ?? "131K"
        let supportsVision = try c.decodeIfPresent(Bool.self, forKey: .supportsVision) ?? false
        let supportsReasoning = try c.decodeIfPresent(Bool.self, forKey: .supportsReasoning) ?? false
        let supportsTools = try c.decodeIfPresent(Bool.self, forKey: .supportsTools) ?? false
        let supportsAudio = try c.decodeIfPresent(Bool.self, forKey: .supportsAudio) ?? false
        let isFeatured = try c.decodeIfPresent(Bool.self, forKey: .isFeatured) ?? false

        self.init(
            id: id,
            name: name,
            provider: provider,
            category: category,
            description: description,
            contextWindow: contextWindow,
            supportsVision: supportsVision,
            supportsReasoning: supportsReasoning,
            supportsTools: supportsTools,
            supportsAudio: supportsAudio,
            isFeatured: isFeatured
        )
    }

    static let featuredFallback: [AIModelInfo] = [
        AIModelInfo(
            id: "gemini-3.8-flash",
            name: "Gemini 3.8 Flash",
            provider: "Google AI Studio",
            category: .flagship,
            description: "Modello principale Google AI Studio con 1.0M di contesto, Vision e Tool calling.",
            contextWindow: "1.0M",
            supportsVision: true,
            supportsTools: true,
            isFeatured: true
        ),
        AIModelInfo(
            id: "north-mini-code-1-0",
            name: "North Mini Code",
            provider: "Cohere • 2 providers",
            category: .coding,
            description: "Modello agentico Cohere North Mini Code specializzato in software engineering e Tools.",
            contextWindow: "256K",
            supportsTools: true,
            isFeatured: true
        ),
        AIModelInfo(
            id: "glm-5.3:free",
            name: "GLM 5.3",
            provider: "Zhipu AI • 3 providers",
            category: .flagship,
            description: "Modello flagship Zhipu GLM 5.3 con contesto 1.0M e supporto function/tool calling.",
            contextWindow: "1.0M",
            supportsTools: true,
            isFeatured: true
        ),
        AIModelInfo(
            id: "deepseek/deepseek-v4-flash-0731free:free",
            name: "DeepSeek V4 Flash",
            provider: "DeepSeek • 3 providers",
            category: .coding,
            description: "DeepSeek V4 Flash con contesto 1.0M e supporto Tools per sviluppo e analisi.",
            contextWindow: "1.0M",
            supportsTools: true,
            isFeatured: true
        ),
        AIModelInfo(
            id: "deepseek-ai/DeepSeek-V4-Pro",
            name: "DeepSeek V4 Pro",
            provider: "DeepSeek • 2 providers",
            category: .reasoning,
            description: "Modello di punta DeepSeek V4 Pro con contesto 1.0M per ragionamento e codice.",
            contextWindow: "1.0M",
            supportsReasoning: true,
            isFeatured: true
        )
    ]

    /// Off-main-thread cached decoder for all 436 models in freellmapi_models.json
    private static let catalogCache = CatalogCacheBox()

    static func loadFullCatalogAsync() async -> [AIModelInfo] {
        if let cached = await catalogCache.get() {
            return cached
        }
        let decoded: [AIModelInfo] = await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "freellmapi_models", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let items = try? JSONDecoder().decode([AIModelInfo].self, from: data),
                  !items.isEmpty else {
                return featuredFallback
            }
            return items
        }.value
        await catalogCache.set(decoded)
        return decoded
    }

    static func infer(from id: String, provider: String = "Provider configurato • Live") -> AIModelInfo {
        let lower = id.lowercased()
        let isReasoning = lower.contains("r1") || lower.contains("o1") || lower.contains("o3") || lower.contains("o4") || lower.contains("think") || lower.contains("qwq") || lower.contains("reason") || lower.contains("reflection")
        let isVision = lower.contains("4o") || lower.contains("4.1") || lower.contains("vision") || lower.contains("gemini") || lower.contains("gemma-3") || lower.contains("gemma-4") || lower.contains("vl") || lower.contains("ocr") || lower.contains("moondream") || lower.contains("omni")
        let isCoding = lower.contains("coder") || lower.contains("codestral") || lower.contains("devstral") || lower.contains("code") || lower.contains("north-mini")
        let isAudio = lower.contains("tts") || lower.contains("audio") || lower.contains("transcribe") || lower.contains("simba") || lower.contains("whisper") || lower.contains("live")
        let isTools = lower.contains("gpt") || lower.contains("gemini") || lower.contains("glm") || lower.contains("qwen") || lower.contains("nemotron") || lower.contains("mistral")

        let category: ModelCategory
        if isCoding { category = .coding }
        else if isReasoning { category = .reasoning }
        else if isAudio || isVision { category = .multimodal }
        else if lower.contains("gpt") || lower.contains("gemini") || lower.contains("deepseek") || lower.contains("glm-5") || lower.contains("minimax") { category = .flagship }
        else { category = .openSource }

        let displayName = id
            .replacingOccurrences(of: ":free", with: "")
            .components(separatedBy: "/").last?
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized ?? id

        return AIModelInfo(
            id: id,
            name: displayName,
            provider: provider,
            category: category,
            description: "Modello pubblicato dal provider configurato. Costi, limiti e disponibilità dipendono dall'account e dal servizio remoto.",
            contextWindow: "131K",
            supportsVision: isVision,
            supportsReasoning: isReasoning,
            supportsTools: isTools,
            supportsAudio: isAudio,
            isFeatured: false
        )
    }
}

private actor CatalogCacheBox {
    private var items: [AIModelInfo]?
    func get() -> [AIModelInfo]? { items }
    func set(_ newItems: [AIModelInfo]) { items = newItems }
}

struct PendingAttachment: Identifiable, Sendable {
    enum AttachmentKind: Sendable {
        case image
        case document
        case archive
    }

    let id = UUID()
    let kind: AttachmentKind
    let fileName: String
    let imageData: Data?
    let extractedText: String?
    let fileData: Data?

    init(
        kind: AttachmentKind,
        fileName: String,
        imageData: Data?,
        extractedText: String?,
        fileData: Data? = nil
    ) {
        self.kind = kind
        self.fileName = fileName
        self.imageData = imageData
        self.extractedText = extractedText
        self.fileData = fileData
    }

    var base64JPEG: String? {
        guard let imageData else { return nil }
        return imageData.base64EncodedString()
    }
}

struct PromptSuggestion: Identifiable, Sendable {
    let id = UUID()
    let icon: String
    let title: String
    let subtitle: String
    let prompt: String
    let tint: Color

    static let defaults: [PromptSuggestion] = [
        PromptSuggestion(
            icon: "hammer.fill",
            title: "Crea Web App Artifact",
            subtitle: "HTML/JS interattivo con anteprima live",
            prompt: "Crea una web app completa e interattiva in un singolo file HTML con CSS moderno e JavaScript che ",
            tint: .indigo
        ),
        PromptSuggestion(
            icon: "chevron.left.forwardslash.chevron.right",
            title: "Scrivi codice Swift",
            subtitle: "Architettura pulita iOS & Liquid Glass",
            prompt: "Scrivi un componente SwiftUI moderno con design Liquid Glass nativo che ",
            tint: .blue
        ),
        PromptSuggestion(
            icon: "sparkles",
            title: "Analizza un'idea",
            subtitle: "Strategia, rischi e piano d'azione",
            prompt: "Analizza in modo approfondito questa idea e crea un piano pratico passo dopo passo: ",
            tint: .teal
        ),
        PromptSuggestion(
            icon: "doc.text.magnifyingglass",
            title: "Riassumi e spiega",
            subtitle: "Concetti complessi resi semplici",
            prompt: "Spiegami in modo chiaro, strutturato e con esempi pratici il seguente argomento: ",
            tint: .purple
        )
    ]

    static let codingDefaults: [PromptSuggestion] = [
        PromptSuggestion(
            icon: "play.rectangle.fill",
            title: "Artifact UI Interattivo",
            subtitle: "Dashboard, calcolatrice o mini-app live",
            prompt: "Costruisci un'interfaccia interattiva completa e responsive in un unico blocco ```html con CSS moderno e JS funzionante per: ",
            tint: .indigo
        ),
        PromptSuggestion(
            icon: "swift",
            title: "Modulo SwiftUI iOS",
            subtitle: "Codice compilabile zero-placeholder",
            prompt: "Implementa in SwiftUI completo e compilabile (senza placeholder) una vista iOS moderna per: ",
            tint: .orange
        ),
        PromptSuggestion(
            icon: "point.3.connected.trianglepath.dotted",
            title: "Architettura & Mermaid",
            subtitle: "Diagramma di flusso + struttura file",
            prompt: "Progetta l'architettura software completa includendo un diagramma ```mermaid e il codice dei moduli principali per: ",
            tint: .teal
        ),
        PromptSuggestion(
            icon: "ladybug.fill",
            title: "Debug & Refactoring",
            subtitle: "Analisi bug, sicurezza e ottimizzazione",
            prompt: "Analizza questo codice, individua bug, problemi di concorrenza o performance e fornisci la versione corretta completa:\n\n",
            tint: .pink
        )
    ]
}

@Observable
@MainActor
final class AppSettings {
    /// Default zero-key endpoint reachable directly from a physical iPhone.
    static let defaultRouterEndpoint = "https://text.pollinations.ai/openai"
    static let freeModelsCatalogURL = "https://freellmapi.co/models"
    private static let endpointMigrationKey = "llm.endpointMigration.classicZeroKey.v12"

    var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "llm.baseURL") }
    }
    var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "llm.apiKey") }
    }
    var selectedModelId: String {
        didSet {
            UserDefaults.standard.set(selectedModelId, forKey: "llm.selectedModelId")
            recordRecentModel(selectedModelId)
        }
    }
    var recentModelIds: [String] {
        didSet { UserDefaults.standard.set(recentModelIds, forKey: "llm.recentModelIds") }
    }
    var temperature: Double {
        didSet { UserDefaults.standard.set(temperature, forKey: "llm.temperature") }
    }
    var maxTokens: Int {
        didSet { UserDefaults.standard.set(maxTokens, forKey: "llm.maxTokens") }
    }
    var enableStreaming: Bool {
        didSet { UserDefaults.standard.set(enableStreaming, forKey: "llm.enableStreaming") }
    }
    var autoGenerateTitles: Bool {
        didSet { UserDefaults.standard.set(autoGenerateTitles, forKey: "llm.autoGenerateTitles") }
    }
    var customInstructionsEnabled: Bool {
        didSet { UserDefaults.standard.set(customInstructionsEnabled, forKey: "llm.customInstructionsEnabled") }
    }
    var aboutUserPrompt: String {
        didSet { UserDefaults.standard.set(aboutUserPrompt, forKey: "llm.aboutUserPrompt") }
    }
    var responseStylePrompt: String {
        didSet { UserDefaults.standard.set(responseStylePrompt, forKey: "llm.responseStylePrompt") }
    }
    var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: "llm.hapticsEnabled") }
    }
    var appearanceMode: Int {
        didSet { UserDefaults.standard.set(appearanceMode, forKey: "llm.appearanceMode") }
    }
    var glassBackdropStyle: Int {
        didSet { UserDefaults.standard.set(glassBackdropStyle, forKey: "llm.glassBackdropStyle") }
    }
    var voiceIdentifier: String {
        didSet { UserDefaults.standard.set(voiceIdentifier, forKey: "llm.voiceIdentifier") }
    }
    var speechRate: Double {
        didSet { UserDefaults.standard.set(speechRate, forKey: "llm.speechRate") }
    }
    var deepReasoningMode: Bool {
        didSet { UserDefaults.standard.set(deepReasoningMode, forKey: "llm.deepReasoningMode") }
    }
    var webContextMode: Bool {
        didSet { UserDefaults.standard.set(webContextMode, forKey: "llm.webContextMode") }
    }
    var codingStudioMode: Bool {
        didSet { UserDefaults.standard.set(codingStudioMode, forKey: "llm.codingStudioMode") }
    }

    init() {
        let defaults = UserDefaults.standard
        let savedBase = defaults.string(forKey: "llm.baseURL") ?? ""
        let normalizedSavedBase = savedBase
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()

        // One-time migration from v11's broken localhost default. Preserve user-selected
        // cloud providers and custom LAN endpoints; only replace known shipped defaults.
        let isPreviousBrokenDefault = normalizedSavedBase.isEmpty ||
            normalizedSavedBase == "http://localhost:3001/v1" ||
            normalizedSavedBase == "http://127.0.0.1:3001/v1" ||
            normalizedSavedBase == "https://freellmapi.co/models"

        let hasAppliedEndpointMigration = defaults.bool(forKey: Self.endpointMigrationKey)
        let initialBaseURL: String
        if !hasAppliedEndpointMigration {
            initialBaseURL = isPreviousBrokenDefault ? Self.defaultRouterEndpoint : savedBase
            defaults.set(initialBaseURL, forKey: "llm.baseURL")
            if isPreviousBrokenDefault {
                // A key saved for the old local router is not a Pollinations key.
                // Clear it so the migrated default is genuinely Zero-Key.
                defaults.set("", forKey: "llm.apiKey")
            }
            defaults.set(true, forKey: Self.endpointMigrationKey)
        } else {
            initialBaseURL = savedBase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? Self.defaultRouterEndpoint
                : savedBase
        }
        self.baseURL = initialBaseURL
        self.apiKey = defaults.string(forKey: "llm.apiKey") ?? ""

        let savedModel = defaults.string(forKey: "llm.selectedModelId") ?? "gemini-3.8-flash"
        let cleanModel = savedModel.isEmpty ? "gemini-3.8-flash" : savedModel
        self.selectedModelId = cleanModel
        self.recentModelIds = defaults.stringArray(forKey: "llm.recentModelIds") ?? [cleanModel]

        self.temperature = defaults.object(forKey: "llm.temperature") as? Double ?? 0.7
        self.maxTokens = defaults.object(forKey: "llm.maxTokens") as? Int ?? 2048
        self.enableStreaming = defaults.object(forKey: "llm.enableStreaming") as? Bool ?? true
        self.autoGenerateTitles = defaults.object(forKey: "llm.autoGenerateTitles") as? Bool ?? true
        self.customInstructionsEnabled = defaults.bool(forKey: "llm.customInstructionsEnabled")
        self.aboutUserPrompt = defaults.string(forKey: "llm.aboutUserPrompt") ?? ""
        self.responseStylePrompt = defaults.string(forKey: "llm.responseStylePrompt") ?? ""
        self.hapticsEnabled = defaults.object(forKey: "llm.hapticsEnabled") as? Bool ?? true
        self.appearanceMode = defaults.integer(forKey: "llm.appearanceMode")
        self.glassBackdropStyle = defaults.integer(forKey: "llm.glassBackdropStyle")
        self.voiceIdentifier = defaults.string(forKey: "llm.voiceIdentifier") ?? ""
        self.speechRate = defaults.object(forKey: "llm.speechRate") as? Double ?? 0.52
        self.deepReasoningMode = defaults.bool(forKey: "llm.deepReasoningMode")
        self.webContextMode = defaults.bool(forKey: "llm.webContextMode")
        self.codingStudioMode = defaults.bool(forKey: "llm.codingStudioMode")
    }

    private func recordRecentModel(_ id: String) {
        let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var updated = recentModelIds.filter { $0.lowercased() != clean.lowercased() }
        updated.insert(clean, at: 0)
        if updated.count > 5 {
            updated = Array(updated.prefix(5))
        }
        if updated != recentModelIds {
            recentModelIds = updated
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    func composeSystemPrompt() -> String {
        var parts: [String] = [
            "Sei un assistente AI avanzato, preciso, chiaro e collaborativo. Rispondi nella lingua dell'utente usando Markdown ben formattato quando appropriato."
        ]

        if codingStudioMode {
            parts.append("""
            MODALITÀ CLAUDE CODING STUDIO & ARTIFACTS ATTIVA:
            Agisci come un Principal Software Engineer e UI Architect di livello senior.
            1. Scrivi SEMPRE codice completo, funzionante, pulito e pronto all'uso (mai placeholder come '// TODO', '// implement here' o codice troncato).
            2. Quando l'utente chiede un'interfaccia web, una mini-app, una dashboard, un gioco, un grafico o un diagramma:
               - Per app web/UI interattive, produci un singolo blocco ```html autocontenuto (con <style> e <script> interni) oppure ```jsx (componente React con classi Tailwind CSS) così da renderizzarsi subito nell'Anteprima Live Artifact.
               - Per grafici vettoriali, usa ```svg autocontenuto.
               - Per diagrammi di flusso, architettura o sequenza, usa ```mermaid valido.
            3. Per codice iOS / SwiftUI, usa API moderne (iOS 18+, Swift Concurrency, @Observable, SwiftData) con gestione completa degli edge-case.
            4. Spiega brevemente le scelte architetturali chiave e lascia che l'Artifact parli da solo.
            """)
        }

        if customInstructionsEnabled {
            if !aboutUserPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parts.append("Informazioni sull'utente:\n\(aboutUserPrompt)")
            }
            if !responseStylePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parts.append("Preferenze sullo stile di risposta:\n\(responseStylePrompt)")
            }
        }

        if deepReasoningMode {
            parts.append("MODALITÀ RAGIONAMENTO PROFONDO ATTIVA: Analizza il problema passo dopo passo, valuta ipotesi alternative, verifica eventuali edge-case e racchiudi il tuo ragionamento interno tra i tag <think> e </think> prima di fornire la risposta finale chiara e strutturata.")
        }

        if webContextMode {
            parts.append("MODALITÀ ANALISI APPROFONDITA: Fornisci dettagli concreti, riferimenti strutturati, fonti logiche e confronti completi.")
        }

        return parts.joined(separator: "\n\n")
    }
}
