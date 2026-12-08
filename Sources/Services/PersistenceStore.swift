import Foundation

public struct AppConfiguration: Codable, Sendable {
    public var serverBaseURL: String
    public var apiKey: String
    public var selectedModelID: String
    public var routingStrategy: RoutingStrategy
    public var systemPrompt: String
    public var temperature: Double
    public var autoOpenCodingStudio: Bool
    public var voiceAutoSpeak: Bool

    public static let `default` = AppConfiguration(
        serverBaseURL: "http://localhost:3000/v1",
        apiKey: "",
        selectedModelID: "deepseek/deepseek-chat-v3",
        routingStrategy: .smartAuto,
        systemPrompt: "Sei LiquidGPT, un assistente AI nativo su iOS. Rispondi in modo chiaro, preciso e ben strutturato. Quando generi interfacce web, app HTML/CSS/JS, SVG o codice completo, racchiudilo sempre in blocchi markdown con il linguaggio specificato.",
        temperature: 0.65,
        autoOpenCodingStudio: false,
        voiceAutoSpeak: true
    )
}

@MainActor
public final class PersistenceStore {
    private let fileManager = FileManager.default
    private let conversationsURL: URL
    private let configURL: URL

    public init() {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let folder = base.appendingPathComponent("LiquidGPT_v12", isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        self.conversationsURL = folder.appendingPathComponent("conversations.json")
        self.configURL = folder.appendingPathComponent("config.json")
    }

    public func loadConversations() -> [Conversation] {
        guard let data = try? Data(contentsOf: conversationsURL),
              let decoded = try? JSONDecoder().decode([Conversation].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveConversations(_ conversations: [Conversation]) {
        let sanitized = conversations.map { conv -> Conversation in
            var copy = conv
            copy.messages = conv.messages.map { msg in
                var m = msg
                m.isStreaming = false
                m.attachments = msg.attachments.filter { $0.data.count <= 2_000_000 }
                return m
            }
            return copy
        }
        if let data = try? JSONEncoder().encode(sanitized) {
            try? data.write(to: conversationsURL, options: [.atomic])
        }
    }

    public func loadConfig() -> AppConfiguration {
        guard let data = try? Data(contentsOf: configURL),
              let decoded = try? JSONDecoder().decode(AppConfiguration.self, from: data) else {
            return .default
        }
        return decoded
    }

    public func saveConfig(_ config: AppConfiguration) {
        if let data = try? JSONEncoder().encode(config) {
            try? data.write(to: configURL, options: [.atomic])
        }
    }
}
