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
    var modelId: String = "gpt-4o"

    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.thread)
    var messages: [ChatMessage] = []

    init(
        id: UUID = UUID(),
        title: String = "Nuova chat",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        modelId: String = "gpt-4o"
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
        self.feedbackRaw = feedback?.rawValue
        self.isError = isError
        self.thread = thread
    }

    var role: MessageRole {
        get { MessageRole(rawValue: roleRaw) ?? .user }
        set { roleRaw = newValue.rawValue }
    }

    var feedback: MessageFeedback? {
        get { feedbackRaw.flatMap(MessageFeedback.init(rawValue:)) }
        set { feedbackRaw = newValue?.rawValue }
    }
}

enum ModelCategory: String, CaseIterable, Codable, Sendable {
    case flagship = "Flagship"
    case reasoning = "Ragionamento"
    case fast = "Veloci"
    case coding = "Codice"
    case openSource = "Open Source"
}

struct AIModelInfo: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let provider: String
    let category: ModelCategory
    let description: String
    let supportsVision: Bool
    let supportsReasoning: Bool
    let contextWindow: String

    static let curatedCatalog: [AIModelInfo] = [
        AIModelInfo(
            id: "gpt-4o",
            name: "GPT-4o",
            provider: "OpenAI / FreeLLM",
            category: .flagship,
            description: "Modello principale per ragionamento, scrittura creativa e visione.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "128K"
        ),
        AIModelInfo(
            id: "o3-mini",
            name: "o3-mini",
            provider: "OpenAI / FreeLLM",
            category: .reasoning,
            description: "Ragionamento logico avanzato step-by-step per matematica e codice.",
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: "200K"
        ),
        AIModelInfo(
            id: "claude-3-7-sonnet",
            name: "Claude 3.7 Sonnet",
            provider: "Anthropic / FreeLLM",
            category: .coding,
            description: "Eccellente per architettura software, refactoring e analisi complesse.",
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: "200K"
        ),
        AIModelInfo(
            id: "deepseek-r1",
            name: "DeepSeek R1",
            provider: "DeepSeek / FreeLLM",
            category: .reasoning,
            description: "Catena di pensiero visibile per problemi scientifici e algoritmici.",
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: "128K"
        ),
        AIModelInfo(
            id: "deepseek-v3",
            name: "DeepSeek V3",
            provider: "DeepSeek / FreeLLM",
            category: .flagship,
            description: "Modello generalista ad alte prestazioni con risposte rapide e precise.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K"
        ),
        AIModelInfo(
            id: "gemini-2.5-pro",
            name: "Gemini 2.5 Pro",
            provider: "Google / FreeLLM",
            category: .flagship,
            description: "Comprensione multimodale profonda e finestra di contesto estesa.",
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: "1M"
        ),
        AIModelInfo(
            id: "gpt-4o-mini",
            name: "GPT-4o mini",
            provider: "OpenAI / FreeLLM",
            category: .fast,
            description: "Risposte istantanee a bassissima latenza per attività quotidiane.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "128K"
        ),
        AIModelInfo(
            id: "llama-3.3-70b",
            name: "Llama 3.3 70B",
            provider: "Meta / FreeLLM",
            category: .openSource,
            description: "Modello open-weights versatile e bilanciato per conversazioni naturali.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K"
        ),
        AIModelInfo(
            id: "qwen-2.5-coder-32b",
            name: "Qwen 2.5 Coder 32B",
            provider: "Alibaba / FreeLLM",
            category: .coding,
            description: "Specializzato in generazione codice Swift, Python, TypeScript e debug.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K"
        )
    ]

    static func infer(from id: String) -> AIModelInfo {
        if let existing = curatedCatalog.first(where: { $0.id.lowercased() == id.lowercased() }) {
            return existing
        }
        let lower = id.lowercased()
        let isReasoning = lower.contains("r1") || lower.contains("o1") || lower.contains("o3") || lower.contains("think") || lower.contains("qwq")
        let isVision = lower.contains("4o") || lower.contains("vision") || lower.contains("gemini") || lower.contains("claude-3")
        let isCoding = lower.contains("coder") || lower.contains("codestral") || lower.contains("sonnet")
        let isFast = lower.contains("mini") || lower.contains("flash") || lower.contains("haiku") || lower.contains("8b")

        let category: ModelCategory
        if isReasoning { category = .reasoning }
        else if isCoding { category = .coding }
        else if isFast { category = .fast }
        else { category = .openSource }

        let displayName = id
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized

        return AIModelInfo(
            id: id,
            name: displayName,
            provider: "FreeLLMAPI",
            category: category,
            description: "Modello rilevato dinamicamente dal tuo endpoint freellmapi.",
            supportsVision: isVision,
            supportsReasoning: isReasoning,
            contextWindow: "128K"
        )
    }
}

struct PendingAttachment: Identifiable, Sendable {
    enum AttachmentKind: Sendable {
        case image
        case document
    }

    let id = UUID()
    let kind: AttachmentKind
    let fileName: String
    let imageData: Data?
    let extractedText: String?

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
            icon: "sparkles",
            title: "Analizza un'idea",
            subtitle: "Strategia, rischi e piano d'azione",
            prompt: "Analizza in modo approfondito questa idea e crea un piano pratico passo dopo passo: ",
            tint: .teal
        ),
        PromptSuggestion(
            icon: "chevron.left.forwardslash.chevron.right",
            title: "Scrivi codice Swift",
            subtitle: "Architettura pulita iOS & Liquid Glass",
            prompt: "Scrivi un componente SwiftUI moderno con design Liquid Glass nativo che ",
            tint: .blue
        ),
        PromptSuggestion(
            icon: "doc.text.magnifyingglass",
            title: "Riassumi e spiega",
            subtitle: "Concetti complessi resi semplici",
            prompt: "Spiegami in modo chiaro, strutturato e con esempi pratici il seguente argomento: ",
            tint: .purple
        ),
        PromptSuggestion(
            icon: "lightbulb.max",
            title: "Brainstorming creativo",
            subtitle: "10 spunti originali ad alto impatto",
            prompt: "Genera 10 idee originali e concrete con pro, contro e prossimi passi per: ",
            tint: .orange
        )
    ]
}

@Observable
@MainActor
final class AppSettings {
    var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "llm.baseURL") }
    }
    var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "llm.apiKey") }
    }
    var selectedModelId: String {
        didSet { UserDefaults.standard.set(selectedModelId, forKey: "llm.selectedModelId") }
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

    init() {
        let defaults = UserDefaults.standard
        self.baseURL = defaults.string(forKey: "llm.baseURL") ?? "http://localhost:3000/v1"
        self.apiKey = defaults.string(forKey: "llm.apiKey") ?? ""
        self.selectedModelId = defaults.string(forKey: "llm.selectedModelId") ?? "gpt-4o"
        self.temperature = defaults.object(forKey: "llm.temperature") as? Double ?? 0.7
        self.maxTokens = defaults.object(forKey: "llm.maxTokens") as? Int ?? 4096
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
