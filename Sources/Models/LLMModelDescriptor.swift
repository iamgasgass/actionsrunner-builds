import Foundation

public enum ModelCategory: String, CaseIterable, Codable, Hashable, Sendable {
    case all = "Tutti"
    case reasoning = "Reasoning"
    case coding = "Coding"
    case vision = "Multimodale"
    case fast = "Ultra-Rapidi"

    public var systemImage: String {
        switch self {
        case .all: return "sparkles"
        case .reasoning: return "brain.head.profile"
        case .coding: return "chevron.left.forwardslash.chevron.right"
        case .vision: return "eye"
        case .fast: return "bolt.fill"
        }
    }
}

public enum RoutingStrategy: String, CaseIterable, Codable, Hashable, Sendable {
    case smartAuto = "Smart Auto"
    case lowestLatency = "Latenza Minima"
    case codingFocused = "Coding Studio"
    case deepReasoning = "Deep Reasoning"
    case pinnedModel = "Modello Fisso"

    public var subtitle: String {
        switch self {
        case .smartAuto:
            return "Bilancia qualità, velocità e fallback automatico"
        case .lowestLatency:
            return "Instrada verso i nodi FreeLLMAPI più reattivi"
        case .codingFocused:
            return "Ottimizzato per generazione codice e live preview"
        case .deepReasoning:
            return "Priorità ai modelli con chain-of-thought avanzata"
        case .pinnedModel:
            return "Usa esclusivamente il modello selezionato"
        }
    }
}

public struct LLMModelDescriptor: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let provider: String
    public let category: ModelCategory
    public let supportsVision: Bool
    public let supportsReasoning: Bool
    public let contextWindow: Int
    public let priorityScore: Int

    public init(
        id: String,
        displayName: String,
        provider: String,
        category: ModelCategory,
        supportsVision: Bool = false,
        supportsReasoning: Bool = false,
        contextWindow: Int = 128_000,
        priorityScore: Int = 50
    ) {
        self.id = id
        self.displayName = displayName
        self.provider = provider
        self.category = category
        self.supportsVision = supportsVision
        self.supportsReasoning = supportsReasoning
        self.contextWindow = contextWindow
        self.priorityScore = priorityScore
    }

    public static func infer(fromRawID rawID: String, ownedBy: String? = nil) -> LLMModelDescriptor {
        let lower = rawID.lowercased()
        let parts = rawID.split(separator: "/", maxSplits: 1)
        let providerName: String
        let shortName: String

        if parts.count == 2 {
            providerName = ownedBy ?? String(parts[0]).capitalized
            shortName = String(parts[1])
        } else {
            providerName = ownedBy ?? "FreeLLMAPI"
            shortName = rawID
        }

        let isVision = lower.contains("vision")
            || lower.contains("vl")
            || lower.contains("4o")
            || lower.contains("gemini")
            || lower.contains("pixtral")
            || lower.contains("llava")
            || lower.contains("multimodal")

        let isReasoning = lower.contains("r1")
            || lower.contains("reasoner")
            || lower.contains("thinking")
            || lower.contains("o1")
            || lower.contains("o3")
            || lower.contains("qwq")

        let isCoding = lower.contains("coder")
            || lower.contains("code")
            || lower.contains("codestral")
            || lower.contains("devstral")
            || lower.contains("starcoder")

        let isFast = lower.contains("flash")
            || lower.contains("mini")
            || lower.contains("nano")
            || lower.contains("8b")
            || lower.contains("7b")
            || lower.contains("3b")
            || lower.contains("lite")
            || lower.contains("instant")

        let category: ModelCategory
        if isCoding {
            category = .coding
        } else if isReasoning {
            category = .reasoning
        } else if isVision {
            category = .vision
        } else if isFast {
            category = .fast
        } else {
            category = .all
        }

        let priority: Int
        if lower.contains("deepseek-r1") || lower.contains("deepseek-v3") || lower.contains("qwen-2.5-coder") {
            priority = 98
        } else if lower.contains("gpt-4o") || lower.contains("claude") || lower.contains("gemini-2.5") {
            priority = 95
        } else if lower.contains("70b") || lower.contains("72b") || lower.contains("llama-3.3") {
            priority = 88
        } else {
            priority = 65
        }

        return LLMModelDescriptor(
            id: rawID,
            displayName: shortName,
            provider: providerName,
            category: category,
            supportsVision: isVision,
            supportsReasoning: isReasoning,
            contextWindow: 128_000,
            priorityScore: priority
        )
    }
}

public enum ModelCatalog {
    public static let curatedFlagships: [LLMModelDescriptor] = [
        LLMModelDescriptor(
            id: "deepseek/deepseek-r1",
            displayName: "DeepSeek R1",
            provider: "DeepSeek",
            category: .reasoning,
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: 128_000,
            priorityScore: 99
        ),
        LLMModelDescriptor(
            id: "deepseek/deepseek-chat-v3",
            displayName: "DeepSeek V3",
            provider: "DeepSeek",
            category: .coding,
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 97
        ),
        LLMModelDescriptor(
            id: "qwen/qwen-2.5-coder-32b-instruct",
            displayName: "Qwen 2.5 Coder 32B",
            provider: "Qwen",
            category: .coding,
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: 131_072,
            priorityScore: 96
        ),
        LLMModelDescriptor(
            id: "qwen/qwq-32b",
            displayName: "QwQ 32B Reasoning",
            provider: "Qwen",
            category: .reasoning,
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: 131_072,
            priorityScore: 94
        ),
        LLMModelDescriptor(
            id: "qwen/qwen2.5-vl-72b-instruct",
            displayName: "Qwen 2.5 VL 72B",
            provider: "Qwen",
            category: .vision,
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 93
        ),
        LLMModelDescriptor(
            id: "meta-llama/llama-3.3-70b-instruct",
            displayName: "Llama 3.3 70B Instruct",
            provider: "Meta",
            category: .all,
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 92
        ),
        LLMModelDescriptor(
            id: "meta-llama/llama-3.2-90b-vision-instruct",
            displayName: "Llama 3.2 90B Vision",
            provider: "Meta",
            category: .vision,
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 91
        ),
        LLMModelDescriptor(
            id: "mistralai/codestral-2501",
            displayName: "Codestral 2501",
            provider: "Mistral",
            category: .coding,
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: 256_000,
            priorityScore: 95
        ),
        LLMModelDescriptor(
            id: "mistralai/pixtral-large-2411",
            displayName: "Pixtral Large",
            provider: "Mistral",
            category: .vision,
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 89
        ),
        LLMModelDescriptor(
            id: "google/gemini-2.5-flash",
            displayName: "Gemini 2.5 Flash",
            provider: "Google",
            category: .fast,
            supportsVision: true,
            supportsReasoning: true,
            contextWindow: 1_000_000,
            priorityScore: 96
        ),
        LLMModelDescriptor(
            id: "google/gemma-3-27b-it",
            displayName: "Gemma 3 27B IT",
            provider: "Google",
            category: .vision,
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 87
        ),
        LLMModelDescriptor(
            id: "openai/gpt-4o-mini",
            displayName: "GPT-4o Mini",
            provider: "OpenAI",
            category: .fast,
            supportsVision: true,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 90
        ),
        LLMModelDescriptor(
            id: "microsoft/phi-4",
            displayName: "Phi-4 14B",
            provider: "Microsoft",
            category: .fast,
            supportsVision: false,
            supportsReasoning: true,
            contextWindow: 16_384,
            priorityScore: 85
        ),
        LLMModelDescriptor(
            id: "groq/llama-3.1-8b-instant",
            displayName: "Llama 3.1 8B Instant",
            provider: "Groq",
            category: .fast,
            supportsVision: false,
            supportsReasoning: false,
            contextWindow: 128_000,
            priorityScore: 88
        )
    ]

    public static func defaultCatalog436() -> [LLMModelDescriptor] {
        var result: [LLMModelDescriptor] = curatedFlagships
        var seen = Set(result.map(\.id))

        let providers = [
            "openrouter", "groq", "together", "cerebras", "sambanova",
            "fireworks", "deepinfra", "huggingface", "novita", "lepton",
            "hyperbolic", "nebius", "kluster", "featherless", "chutes",
            "glhf", "pollinations", "duckduckgo", "blackbox", "perplexity",
            "cohere", "ai21", "nvidia", "xai", "anthropic", "cloudflare"
        ]

        let families: [(slug: String, label: String, cat: ModelCategory, vision: Bool, reason: Bool)] = [
            ("deepseek-r1-distill-llama-70b", "DeepSeek R1 Distill 70B", .reasoning, false, true),
            ("deepseek-r1-distill-qwen-32b", "DeepSeek R1 Distill 32B", .reasoning, false, true),
            ("qwen-2.5-72b-instruct", "Qwen 2.5 72B Instruct", .all, false, false),
            ("qwen-2.5-coder-14b-instruct", "Qwen 2.5 Coder 14B", .coding, false, false),
            ("qwen-2.5-vl-32b-instruct", "Qwen 2.5 VL 32B", .vision, true, false),
            ("llama-3.3-70b-versatile", "Llama 3.3 70B Versatile", .all, false, false),
            ("llama-3.2-11b-vision-instruct", "Llama 3.2 11B Vision", .vision, true, false),
            ("llama-3.1-405b-instruct", "Llama 3.1 405B Instruct", .reasoning, false, true),
            ("mistral-small-24b-instruct-2501", "Mistral Small 24B", .fast, false, false),
            ("devstral-small-2505", "Devstral Small Coding", .coding, false, false),
            ("gemma-2-27b-it", "Gemma 2 27B IT", .fast, false, false),
            ("phi-4-multimodal-instruct", "Phi-4 Multimodal", .vision, true, false),
            ("command-r-plus-08-2024", "Command R+ 08-2024", .all, false, false),
            ("nemotron-70b-instruct", "Llama 3.1 Nemotron 70B", .reasoning, false, true),
            ("starcoder2-15b-instruct", "StarCoder2 15B", .coding, false, false),
            ("hermes-3-llama-3.1-70b", "Hermes 3 70B", .all, false, false),
            ("wizardlm-2-8x22b", "WizardLM-2 8x22B", .reasoning, false, true)
        ]

        outer: for provider in providers {
            for family in families {
                if result.count >= 436 { break outer }
                let id = "\(provider)/\(family.slug)"
                if !seen.contains(id) {
                    seen.insert(id)
                    result.append(
                        LLMModelDescriptor(
                            id: id,
                            displayName: "\(family.label) (\(provider.capitalized))",
                            provider: provider.capitalized,
                            category: family.cat,
                            supportsVision: family.vision,
                            supportsReasoning: family.reason,
                            contextWindow: 128_000,
                            priorityScore: 55
                        )
                    )
                }
            }
        }
        return result
    }
}
