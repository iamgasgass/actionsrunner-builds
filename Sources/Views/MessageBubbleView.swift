import SwiftUI

public struct MessageBubbleView: View {
    public let message: ChatMessage
    public let onOpenArtifact: (ArtifactItem) -> Void
    public let onCopyText: (String) -> Void

    public init(
        message: ChatMessage,
        onOpenArtifact: @escaping (ArtifactItem) -> Void,
        onCopyText: @escaping (String) -> Void
    ) {
        self.message = message
        self.onOpenArtifact = onOpenArtifact
        self.onCopyText = onCopyText
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if message.role == .user {
                Spacer(minLength: 42)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 8) {
                if message.role == .assistant {
                    headerBadge
                }

                if !message.attachments.isEmpty {
                    attachmentStrip
                }

                bubbleBody

                if !message.artifacts.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(message.artifacts) { artifact in
                            artifactCard(artifact)
                        }
                    }
                }
            }

            if message.role == .assistant {
                Spacer(minLength: 18)
            }
        }
    }

    private var headerBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "drop.fill")
                .font(.caption2)
                .foregroundStyle(.cyan)

            Text(message.modelUsed ?? "LiquidGPT")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.88))

            if let provider = message.providerUsed {
                Text("• \(provider)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
            }

            if let latency = message.latencyMs {
                Text("• \(latency) ms")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.cyan.opacity(0.85))
            }

            if message.isStreaming {
                ProgressView()
                    .scaleEffect(0.6)
                    .tint(.cyan)
            }
        }
    }

    @ViewBuilder
    private var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(message.attachments) { item in
                    HStack(spacing: 6) {
                        Image(systemName: item.kind == .image ? "photo.fill" : "doc.text.fill")
                            .foregroundStyle(.cyan)
                        Text(item.filename)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .liquidGlassSurface(cornerRadius: 12, tintOpacity: 0.12)
                }
            }
        }
    }

    private var bubbleBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            if message.content.isEmpty && message.isStreaming {
                HStack(spacing: 6) {
                    Circle().fill(Color.cyan).frame(width: 6, height: 6)
                    Circle().fill(Color.cyan.opacity(0.7)).frame(width: 6, height: 6)
                    Circle().fill(Color.cyan.opacity(0.4)).frame(width: 6, height: 6)
                }
                .padding(.vertical, 4)
            } else {
                Text(LocalizedStringKey(message.content))
                    .font(.body)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
            }

            if message.role == .assistant && !message.isStreaming && !message.content.isEmpty {
                HStack(spacing: 14) {
                    Button {
                        onCopyText(message.content)
                    } label: {
                        Label("Copia", systemImage: "doc.on.doc")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .liquidGlassSurface(
            cornerRadius: 20,
            tintOpacity: message.role == .user ? 0.22 : 0.08
        )
    }

    private func artifactCard(_ artifact: ArtifactItem) -> some View {
        Button {
            onOpenArtifact(artifact)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.cyan.opacity(0.18))
                        .frame(width: 38, height: 38)
                    Image(systemName: artifact.language.supportsLivePreview ? "play.rectangle.fill" : "curlybraces")
                        .foregroundStyle(.cyan)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(artifact.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(artifact.language.supportsLivePreview ? "Apri Live Preview in Coding Studio" : "Ispeziona codice in Coding Studio")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.cyan)
            }
            .padding(12)
            .liquidGlassSurface(cornerRadius: 16, tintOpacity: 0.15)
        }
        .buttonStyle(.plain)
    }
}
