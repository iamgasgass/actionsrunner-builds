import SwiftUI

struct MessageBubbleView: View {
    let message: ChatMessage
    let isStreaming: Bool
    let availableModels: [AIModelInfo]
    let settings: AppSettings
    let onRegenerate: (String?) -> Void
    let onEditUserMessage: (String) -> Void
    let onSaveContext: () -> Void
    let onOpenCanvas: (String, String) -> Void

    @State private var isReasoningExpanded = false
    @State private var copied = false
    @State private var isEditing = false
    @State private var editedText = ""

    private let speech = SpeechService.shared

    var body: some View {
        if message.role == .user {
            userMessageView
        } else {
            assistantMessageView
        }
    }

    // MARK: - User Message Bubble

    private var userMessageView: some View {
        HStack {
            Spacer(minLength: 48)

            VStack(alignment: .trailing, spacing: 8) {
                if !message.imageBase64List.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(message.imageBase64List.enumerated()), id: \.offset) { _, b64 in
                                if let data = Data(base64Encoded: b64),
                                   let uiImage = UIImage(data: data) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 140, height: 140)
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.3), lineWidth: 0.8)
                                        }
                                }
                            }
                        }
                    }
                }

                if !message.attachmentNames.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(message.attachmentNames, id: \.self) { name in
                            Label(name, systemImage: "doc.fill")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .liquidGlassCapsule(interactive: false)
                        }
                    }
                }

                if !message.fileAttachments.isEmpty {
                    VStack(alignment: .trailing, spacing: 7) {
                        ForEach(message.fileAttachments) { attachment in
                            ChatFileAttachmentCard(attachment: attachment)
                        }
                    }
                }

                if isEditing {
                    VStack(alignment: .trailing, spacing: 8) {
                        TextField("Modifica messaggio", text: $editedText, axis: .vertical)
                            .textFieldStyle(.plain)
                            .padding(12)
                            .liquidGlass(cornerRadius: 18)

                        HStack(spacing: 8) {
                            Button("Annulla") {
                                isEditing = false
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .liquidGlassCapsule()

                            Button("Invia") {
                                let clean = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !clean.isEmpty {
                                    isEditing = false
                                    onEditUserMessage(clean)
                                }
                            }
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.accentColor, in: Capsule())
                        }
                    }
                } else if !message.content.isEmpty {
                    Text(message.content)
                        .font(.body)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .liquidGlass(cornerRadius: 22, interactive: true)
                        .contextMenu {
                            Button {
                                UIPasteboard.general.string = message.content
                                HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                            } label: {
                                Label("Copia testo", systemImage: "doc.on.doc")
                            }

                            Button {
                                editedText = message.content
                                isEditing = true
                            } label: {
                                Label("Modifica messaggio", systemImage: "pencil")
                            }
                        }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Assistant Message View

    private var assistantMessageView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    Circle()
                        .frame(width: 28, height: 28)
                        .liquidGlassCircle(interactive: false)
                    ChatGPTKnotLogo(size: 16, isSpinning: isStreaming)
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 10) {
                    if !message.reasoningContent.isEmpty {
                        reasoningAccordion
                    }

                    if message.isError {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(message.content)
                                .font(.callout)
                                .foregroundStyle(.primary)
                        }
                        .padding(12)
                        .liquidGlass(cornerRadius: 16, tint: .orange)
                    } else if message.content.isEmpty && isStreaming {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 9, height: 9)
                                .scaleEffect(isStreaming ? 1.15 : 0.85)
                                .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: isStreaming)
                            Text("Elaborazione...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 4)
                    } else {
                        MarkdownRendererView(
                            markdown: isStreaming ? message.content + " ●" : message.content,
                            onOpenCanvas: onOpenCanvas
                        )
                    }

                    if !message.fileAttachments.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(message.fileAttachments) { attachment in
                                ChatFileAttachmentCard(attachment: attachment)
                            }
                        }
                    }

                    if !isStreaming && !message.content.isEmpty {
                        actionButtonsRow
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
    }

    private var reasoningAccordion: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "brain.head.profile")
                        .font(.caption)
                    Text(
                        isStreaming && message.content.isEmpty
                        ? "Ragionamento in corso..."
                        : String(format: "Ragionamento (%.1fs)", max(0.4, message.thinkingDurationSeconds))
                    )
                    .font(.caption.weight(.medium))
                    Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            if isReasoningExpanded {
                Text(message.reasoningContent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .liquidGlass(cornerRadius: 14)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var actionButtonsRow: some View {
        HStack(spacing: 14) {
            // Copy
            Button {
                UIPasteboard.general.string = message.content
                HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                withAnimation { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                    withAnimation { copied = false }
                }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(copied ? Color.accentColor : .secondary)
            }

            // Read Aloud (TTS with user voice & speech rate settings)
            let isSpeakingThis = speech.isSpeaking && speech.speakingMessageId == message.id
            Button {
                HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                if isSpeakingThis {
                    speech.stopSpeaking()
                } else {
                    speech.speak(
                        text: message.content,
                        messageId: message.id,
                        voiceIdentifier: settings.voiceIdentifier,
                        rate: settings.speechRate
                    )
                }
            } label: {
                Image(systemName: isSpeakingThis ? "stop.circle.fill" : "speaker.wave.2")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isSpeakingThis ? Color.accentColor : .secondary)
            }

            // Regenerate (with quick model switcher)
            Menu {
                Button {
                    onRegenerate(nil)
                } label: {
                    Label("Rigenera risposta", systemImage: "arrow.clockwise")
                }

                Divider()

                Section("Cambia modello") {
                    ForEach(availableModels.prefix(8)) { model in
                        Button {
                            onRegenerate(model.id)
                        } label: {
                            Label(model.name, systemImage: "cpu")
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            // Thumbs Up
            Button {
                HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                message.feedback = (message.feedback == .positive) ? nil : .positive
                onSaveContext()
            } label: {
                Image(systemName: message.feedback == .positive ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(message.feedback == .positive ? Color.accentColor : .secondary)
            }

            // Thumbs Down
            Button {
                HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                message.feedback = (message.feedback == .negative) ? nil : .negative
                onSaveContext()
            } label: {
                Image(systemName: message.feedback == .negative ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(message.feedback == .negative ? .orange : .secondary)
            }

            // Share
            ShareLink(item: message.content) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}
