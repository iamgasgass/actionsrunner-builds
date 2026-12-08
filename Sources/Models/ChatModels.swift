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
    var modelId: String = "openai"

    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.thread)
    var messages: [ChatMessage] = []

    init(
        id: UUID = UUID(),
        title: String = "Nuova chat",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        modelId: String = "openai"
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
    case coding = "Coding & Artifacts"
    case flagship = "Flagship"
    case reasoning = "Ragionamento"
    case fast = "Veloci & Web"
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
    let isFree: Bool
    let worksWithoutKey: Bool

    static let curatedCatalog: [AIModelInfo] = [
        // Top Coding & Artifacts FREE Models (Late 2026 Verified)
        AIModelInfo(
            id: "qwen-coder",
            name: "Qwen 2.5 Coder 32B",
            provider: "Alibaba • Zero-Key",
            category: .coding,
            description: "Top modello coding Zero-Key per SwiftUI, Python, TypeScript e Web Artifacts senza API key.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "cohere/north-mini-code:free",
            name: "Cohere North Mini Code",
            provider: "Cohere • Free Key",
            category: .coding,
            description: "Modello agentico 30B MoE specializzato in software engineering, CLI e refactoring multi-file.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "256K",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "qwen/qwen3.8-27b:free",
            name: "Qwen3.8 27B Vision Code",
            provider: "Alibaba • Free Key",
            category: .coding,
            description: "Coding multimodale di ultima generazione: analizza screenshot UI e genera codice completo.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "262K",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "mistralai/devstral-small:free",
            name: "Devstral Small",
            provider: "Mistral • Free Key",
            category: .coding,
            description: "Modello di sviluppo ottimizzato per analisi repository, bug-fixing e script.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),

        // Flagship FREE Models
        AIModelInfo(
            id: "openai",
            name: "GPT-5 Nano / GPT-4o",
            provider: "OpenAI • Zero-Key",
            category: .flagship,
            description: "Modello principale gratuito per chat generalista, ragionamento e visione senza API key.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "openai-large",
            name: "GPT-4.1",
            provider: "OpenAI • Zero-Key",
            category: .flagship,
            description: "Modello di punta ad alta precisione con contesto 1M per progetti complessi e UI Vision.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "1M",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "deepseek",
            name: "DeepSeek V3.1",
            provider: "DeepSeek • Zero-Key",
            category: .flagship,
            description: "Modello generalista e full-stack di nuova generazione con risposte profonde e accurate.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "gemini",
            name: "Gemini 2.5 Flash Lite",
            provider: "Google • Zero-Key",
            category: .flagship,
            description: "Comprensione multimodale rapida e finestra di contesto estesa fino a 1M.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "1M",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "mistral",
            name: "Mistral Small 3.2 (24B)",
            provider: "Mistral • Zero-Key",
            category: .flagship,
            description: "Modello europeo multilingua con ottimo supporto per l'italiano e istruzioni strutturate.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "openrouter/free",
            name: "OpenRouter Auto Free",
            provider: "OpenRouter • Free Key",
            category: .flagship,
            description: "Router automatico che sceglie in tempo reale il miglior modello :free disponibile.",
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),

        // Reasoning FREE Models
        AIModelInfo(
            id: "openai-reasoning",
            name: "OpenAI o4-mini",
            provider: "OpenAI • Zero-Key",
            category: .reasoning,
            description: "Ragionamento logico avanzato step-by-step per algoritmi, matematica e debug.",
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: "200K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "thinkingmachines/inkling:free",
            name: "Thinking Machines Inkling",
            provider: "Thinking Machines • Free Key",
            category: .reasoning,
            description: "Modello MoE multimodale con 1M di contesto per ragionamento profondo su intere codebase.",
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: "1M",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "deepseek/deepseek-r1:free",
            name: "DeepSeek R1",
            provider: "DeepSeek • Free Key",
            category: .reasoning,
            description: "Catena di pensiero visibile (<think>) per problemi algoritmici e scientifici.",
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "qwen/qwq-32b:free",
            name: "Qwen QwQ 32B",
            provider: "Alibaba • Free Key",
            category: .reasoning,
            description: "Modello open-weights focalizzato su deduzione logica e problem solving avanzato.",
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),

        // Fast & Web Search FREE Models
        AIModelInfo(
            id: "openai-fast",
            name: "GPT-4.1 Nano",
            provider: "OpenAI • Zero-Key",
            category: .fast,
            description: "Risposte istantanee a bassissima latenza per attività quotidiane e chat veloci.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "1M",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "searchgpt",
            name: "SearchGPT (Web Live)",
            provider: "Pollinations • Zero-Key",
            category: .fast,
            description: "Motore AI connesso al web per documentazione, librerie e notizie aggiornate in tempo reale.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "roblox-rp",
            name: "Llama 3.1 8B Fast",
            provider: "Meta • Zero-Key",
            category: .fast,
            description: "Conversazione leggera, fluida e ultra-reattiva senza chiave API.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "phi",
            name: "Microsoft Phi-4",
            provider: "Microsoft • Zero-Key",
            category: .fast,
            description: "Modello compatto ad alta efficienza per sintesi, logica e domande rapide.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "google/gemini-2.0-flash-exp:free",
            name: "Gemini 2.0 Flash",
            provider: "Google • Free Key",
            category: .fast,
            description: "Streaming ultra-rapido multimodale per analisi documenti e immagini su OpenRouter.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "1M",
            isFree: true,
            worksWithoutKey: false
        ),

        // Open Source & Specialized FREE Models
        AIModelInfo(
            id: "meta-llama/llama-3.3-70b-instruct:free",
            name: "Llama 3.3 70B",
            provider: "Meta • Free Key",
            category: .openSource,
            description: "Modello open-weights versatile e bilanciato per conversazioni naturali e analisi.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "google/gemma-3-27b-it:free",
            name: "Gemma 3 27B",
            provider: "Google • Free Key",
            category: .openSource,
            description: "Modello aperto multimodale ad alte prestazioni con ottimo supporto multilingua.",
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: false
        ),
        AIModelInfo(
            id: "bidara",
            name: "NASA BIDARA",
            provider: "NASA • Zero-Key",
            category: .openSource,
            description: "Assistente scientifico specializzato in ricerca, biologia e progettazione biomimetica.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        ),
        AIModelInfo(
            id: "unity",
            name: "Unity Creative",
            provider: "Pollinations • Zero-Key",
            category: .openSource,
            description: "Modello creativo per storytelling, brainstorming e scrittura libera senza key.",
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: true
        )
    ]

    static func infer(from id: String) -> AIModelInfo {
        if let existing = curatedCatalog.first(where: { $0.id.lowercased() == id.lowercased() }) {
            return existing
        }
        let lower = id.lowercased()
        let isReasoning = lower.contains("r1") || lower.contains("o1") || lower.contains("o3") || lower.contains("o4") || lower.contains("think") || lower.contains("qwq") || lower.contains("reason") || lower.contains("inkling")
        let isVision = lower.contains("4o") || lower.contains("4.1") || lower.contains("vision") || lower.contains("gemini") || lower.contains("claude") || lower.contains("gemma-3") || lower.contains("vl") || lower.contains("qwen3.8")
        let isCoding = lower.contains("coder") || lower.contains("codestral") || lower.contains("devstral") || lower.contains("code")
        let isFast = lower.contains("mini") || lower.contains("flash") || lower.contains("haiku") || lower.contains("nano") || lower.contains("fast") || lower.contains("8b") || lower.contains("lite") || lower.contains("search")

        let category: ModelCategory
        if isCoding { category = .coding }
        else if isReasoning { category = .reasoning }
        else if isFast { category = .fast }
        else if lower.contains("gpt") || lower.contains("openai") || lower.contains("gemini") || lower.contains("deepseek") { category = .flagship }
        else { category = .openSource }

        let zeroKeyIDs: Set<String> = [
            "openai", "openai-fast", "openai-large", "openai-reasoning",
            "qwen-coder", "deepseek", "gemini", "searchgpt",
            "mistral", "roblox-rp", "phi", "bidara", "unity"
        ]
        let isZeroKey = zeroKeyIDs.contains(lower)

        let displayName = id
            .replacingOccurrences(of: ":free", with: "")
            .components(separatedBy: "/").last?
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized ?? id

        return AIModelInfo(
            id: id,
            name: displayName,
            provider: isZeroKey ? "Zero-Key Cloud" : "FREE Catalog",
            category: category,
            description: isZeroKey
                ? "Modello gratuito pronto all'uso senza API key."
                : "Modello FREE sincronizzato (compatibile anche con fallback Zero-Key).",
            supportsVision: isVision,
            supportsReasoning: isReasoning,
            contextWindow: "128K",
            isFree: true,
            worksWithoutKey: isZeroKey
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
    static let defaultCloudEndpoint = "https://text.pollinations.ai/openai"
    static let freeModelsCatalogURL = "https://freellmapi.co/models"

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
    var codingStudioMode: Bool {
        didSet { UserDefaults.standard.set(codingStudioMode, forKey: "llm.codingStudioMode") }
    }

    init() {
        let defaults = UserDefaults.standard
        let savedBase = defaults.string(forKey: "llm.baseURL")
        let legacyReadOnlyEndpoints = [
            "http://localhost:3000/v1",
            "https://freellmapi.co/v1",
            "https://freellmapi.co",
            "https://freellmapi.co/models"
        ]
        let initialBaseURL: String
        if let savedBase, !savedBase.isEmpty, !legacyReadOnlyEndpoints.contains(savedBase.lowercased()) {
            initialBaseURL = savedBase
        } else {
            initialBaseURL = Self.defaultCloudEndpoint
            defaults.set(Self.defaultCloudEndpoint, forKey: "llm.baseURL")
        }
        self.baseURL = initialBaseURL
        self.apiKey = defaults.string(forKey: "llm.apiKey") ?? ""

        let savedModel = defaults.string(forKey: "llm.selectedModelId") ?? "openai"
        let deprecatedModels = ["gpt-4o", "claude-3-7-sonnet", "claude-hybridspace"]
        if deprecatedModels.contains(savedModel.lowercased()) && initialBaseURL.lowercased().contains("pollinations.ai") {
            self.selectedModelId = "openai"
            defaults.set("openai", forKey: "llm.selectedModelId")
        } else {
            self.selectedModelId = savedModel
        }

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

    var isZeroKeyPollinationsMode: Bool {
        baseURL.lowercased().contains("pollinations.ai") && apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isCloudFreeMode: Bool {
        let lower = baseURL.lowercased()
        return lower.contains("pollinations.ai") || lower.contains("freellmapi.co") || lower.contains("openrouter.ai") || lower.contains("groq.com") || lower.contains("generativelanguage.googleapis.com")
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
