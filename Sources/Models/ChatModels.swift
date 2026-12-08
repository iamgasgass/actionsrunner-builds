import Foundation

public enum MessageRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

public enum AttachmentKind: String, Codable, Sendable {
    case image
    case document
}

public struct ChatAttachment: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let kind: AttachmentKind
    public let filename: String
    public let mimeType: String
    public let data: Data

    public init(
        id: UUID = UUID(),
        kind: AttachmentKind,
        filename: String,
        mimeType: String,
        data: Data
    ) {
        self.id = id
        self.kind = kind
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
    }

    public var base64DataURL: String {
        "data:\(mimeType);base64,\(data.base64EncodedString())"
    }
}

public enum ArtifactLanguage: String, Codable, CaseIterable, Sendable {
    case html = "html"
    case svg = "svg"
    case markdown = "markdown"
    case javascript = "javascript"
    case swift = "swift"
    case python = "python"
    case css = "css"
    case json = "json"
    case plainText = "text"

    public var displayName: String {
        switch self {
        case .html: return "HTML5 Live App"
        case .svg: return "Vettoriale SVG"
        case .markdown: return "Documento Markdown"
        case .javascript: return "JavaScript"
        case .swift: return "Swift"
        case .python: return "Python"
        case .css: return "CSS"
        case .json: return "JSON"
        case .plainText: return "Testo"
        }
    }

    public var supportsLivePreview: Bool {
        switch self {
        case .html, .svg, .markdown:
            return true
        default:
            return false
        }
    }

    public var fileExtension: String {
        switch self {
        case .html: return "html"
        case .svg: return "svg"
        case .markdown: return "md"
        case .javascript: return "js"
        case .swift: return "swift"
        case .python: return "py"
        case .css: return "css"
        case .json: return "json"
        case .plainText: return "txt"
        }
    }

    public static func fromFence(_ raw: String) -> ArtifactLanguage {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch cleaned {
        case "html", "htm": return .html
        case "svg": return .svg
        case "md", "markdown": return .markdown
        case "js", "javascript", "jsx", "ts", "tsx": return .javascript
        case "swift": return .swift
        case "py", "python": return .python
        case "css", "scss": return .css
        case "json": return .json
        default: return .plainText
        }
    }
}

public struct ArtifactItem: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var language: ArtifactLanguage
    public var code: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        language: ArtifactLanguage,
        code: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.language = language
        self.code = code
        self.createdAt = createdAt
    }
}

public struct ChatMessage: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let role: MessageRole
    public var content: String
    public let timestamp: Date
    public var modelUsed: String?
    public var providerUsed: String?
    public var latencyMs: Int?
    public var attachments: [ChatAttachment]
    public var artifacts: [ArtifactItem]
    public var isStreaming: Bool

    public init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        timestamp: Date = Date(),
        modelUsed: String? = nil,
        providerUsed: String? = nil,
        latencyMs: Int? = nil,
        attachments: [ChatAttachment] = [],
        artifacts: [ArtifactItem] = [],
        isStreaming: Bool = false
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.modelUsed = modelUsed
        self.providerUsed = providerUsed
        self.latencyMs = latencyMs
        self.attachments = attachments
        self.artifacts = artifacts
        self.isStreaming = isStreaming
    }
}

public struct Conversation: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var messages: [ChatMessage]
    public var updatedAt: Date
    public var preferredModelID: String?

    public init(
        id: UUID = UUID(),
        title: String = "Nuova Chat",
        messages: [ChatMessage] = [],
        updatedAt: Date = Date(),
        preferredModelID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
        self.preferredModelID = preferredModelID
    }
}
