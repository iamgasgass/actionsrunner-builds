import SwiftUI

public struct VoiceModeView: View {
    @Bindable public var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var dictation = SpeechDictationService()
    @State private var speaker = VoiceSynthesisService()
    @State private var liveTranscript: String = ""
    @State private var assistantReplyPreview: String = "Tocca il microfono per parlare con LiquidGPT"
    @State private var pulseScale: CGFloat = 1.0

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        ZStack {
            LiquidMeshBackground()

            VStack(spacing: 28) {
                HStack {
                    Label(store.selectedModel.displayName, systemImage: "waveform")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassSurface(cornerRadius: 14, tintOpacity: 0.12)

                    Spacer()

                    Button {
                        cleanupAndClose()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal)

                Spacer()

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.cyan.opacity(0.55),
                                    Color.blue.opacity(0.25),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 20,
                                endRadius: 150
                            )
                        )
                        .frame(width: 260, height: 260)
                        .scaleEffect(pulseScale + CGFloat(dictation.audioLevel) * 0.35)

                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 168, height: 168)
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [.white.opacity(0.65), .cyan.opacity(0.35)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.5
                                )
                        }
                        .shadow(color: .cyan.opacity(0.35), radius: 24)

                    Image(systemName: statusSymbol)
                        .font(.system(size: 46, weight: .light))
                        .foregroundStyle(.white)
                }
                .onTapGesture {
                    handleOrbTap()
                }

                VStack(spacing: 10) {
                    Text(dictation.isRecording ? (liveTranscript.isEmpty ? "In ascolto..." : liveTranscript) : assistantReplyPreview)
                        .font(.title3.weight(.medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .lineLimit(5)
                        .padding(.horizontal, 24)

                    if let err = dictation.permissionError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }

                Spacer()

                HStack(spacing: 24) {
                    if dictation.isRecording {
                        Button {
                            sendVoiceTurn()
                        } label: {
                            Label("Invia Ora", systemImage: "paperplane.fill")
                                .font(.headline)
                                .foregroundStyle(.black)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 14)
                                .background(Capsule().fill(Color.cyan))
                        }
                    } else {
                        Button {
                            handleOrbTap()
                        } label: {
                            Label(speaker.isSpeaking ? "Interrompi" : "Parla", systemImage: speaker.isSpeaking ? "stop.fill" : "mic.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 14)
                                .liquidGlassSurface(cornerRadius: 28, tintOpacity: 0.18)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                pulseScale = 1.08
            }
            Task {
                await startListening()
            }
        }
        .onDisappear {
            dictation.stopDictation()
            speaker.stop()
        }
    }

    private var statusSymbol: String {
        if dictation.isRecording { return "mic.fill" }
        if store.isGenerating { return "sparkles" }
        if speaker.isSpeaking { return "speaker.wave.3.fill" }
        return "waveform"
    }

    private func handleOrbTap() {
        if speaker.isSpeaking {
            speaker.stop()
            Task { await startListening() }
        } else if dictation.isRecording {
            sendVoiceTurn()
        } else {
            Task { await startListening() }
        }
    }

    private func startListening() async {
        liveTranscript = ""
        await dictation.startDictation { text in
            liveTranscript = text
        }
    }

    private func sendVoiceTurn() {
        let captured = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        dictation.stopDictation()
        guard !captured.isEmpty else { return }

        assistantReplyPreview = "Elaborazione risposta..."
        store.sendCurrentPrompt(overrideText: captured) { reply in
            assistantReplyPreview = reply
            if store.config.voiceAutoSpeak {
                speaker.speak(reply)
            }
        }
    }

    private func cleanupAndClose() {
        dictation.stopDictation()
        speaker.stop()
        dismiss()
    }
}
