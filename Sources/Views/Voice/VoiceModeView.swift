import SwiftUI

struct VoiceModeView: View {
    let settings: AppSettings
    let onAppendConversationTurn: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    private let speech = SpeechService.shared

    enum VoicePhase {
        case listening
        case thinking
        case speaking
        case muted
    }

    @State private var phase: VoicePhase = .listening
    @State private var userTranscript = ""
    @State private var assistantReply = ""
    @State private var showCaptions = true
    @State private var orbRotation: Double = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var activeTask: Task<Void, Never>? = nil

    var body: some View {
        ZStack {
            AuroraGlassBackdrop(style: 0)

            VStack(spacing: 24) {
                // Top Header
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(phaseColor)
                            .frame(width: 8, height: 8)
                        Text(settings.selectedModelId)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .liquidGlassCapsule(interactive: false)

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            showCaptions.toggle()
                        }
                    } label: {
                        Image(systemName: showCaptions ? "captions.bubble.fill" : "captions.bubble")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 38, height: 38)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                Spacer()

                // Fluid Liquid Glass Voice Orb
                ZStack {
                    // Outer refractive halo
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    phaseColor.opacity(0.35),
                                    Color.blue.opacity(0.12),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 30,
                                endRadius: 165
                            )
                        )
                        .frame(width: 310, height: 310)
                        .scaleEffect(1.0 + speech.audioLevel * 0.38 + (phase == .speaking ? 0.14 : 0))
                        .animation(.easeOut(duration: 0.14), value: speech.audioLevel)

                    // Inner Liquid Glass Sphere
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [
                                    Color.teal.opacity(0.75),
                                    Color.cyan.opacity(0.65),
                                    Color.indigo.opacity(0.75),
                                    Color.mint.opacity(0.7),
                                    Color.teal.opacity(0.75)
                                ],
                                center: .center
                            )
                        )
                        .frame(width: 190, height: 190)
                        .blur(radius: 18)
                        .rotationEffect(.degrees(orbRotation))
                        .scaleEffect(pulseScale)

                    Circle()
                        .frame(width: 186, height: 186)
                        .liquidGlassCircle(interactive: true, tint: phaseColor)
                        .scaleEffect(1.0 + speech.audioLevel * 0.18)
                        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: speech.audioLevel)

                    Image(systemName: phaseIcon)
                        .font(.system(size: 38, weight: .light))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .onTapGesture {
                    if phase == .speaking {
                        speech.stopSpeaking()
                        startListeningCycle()
                    } else if phase == .listening && !speech.transcribedText.isEmpty {
                        processSpokenQuery(speech.transcribedText)
                    }
                }

                // Live Captions Card
                if showCaptions {
                    VStack(spacing: 8) {
                        Text(phaseLabel)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)

                        if !userTranscript.isEmpty {
                            Text("“\(userTranscript)”")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }

                        if !assistantReply.isEmpty {
                            ScrollView {
                                Text(assistantReply)
                                    .font(.callout.weight(.medium))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxHeight: 110)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .liquidGlass(cornerRadius: 22)
                    .padding(.horizontal, 24)
                }

                Spacer()

                // Bottom Controls (Mute & End Call)
                HStack(spacing: 42) {
                    Button {
                        HapticManager.shared.impact(.medium, enabled: settings.hapticsEnabled)
                        if phase == .muted {
                            startListeningCycle()
                        } else {
                            activeTask?.cancel()
                            speech.stopRecording()
                            speech.stopSpeaking()
                            phase = .muted
                        }
                    } label: {
                        Image(systemName: phase == .muted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(phase == .muted ? .orange : .primary)
                            .frame(width: 64, height: 64)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticManager.shared.impact(.medium, enabled: settings.hapticsEnabled)
                        cleanupAndDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 64, height: 64)
                            .background(Color.red.opacity(0.88), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 34)
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) {
                orbRotation = 360
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                pulseScale = 1.06
            }
            startListeningCycle()
        }
        .onDisappear {
            activeTask?.cancel()
            speech.stopRecording()
            speech.stopSpeaking()
        }
    }

    private var phaseColor: Color {
        switch phase {
        case .listening: return .teal
        case .thinking: return .indigo
        case .speaking: return .cyan
        case .muted: return .orange
        }
    }

    private var phaseIcon: String {
        switch phase {
        case .listening: return "waveform"
        case .thinking: return "sparkles"
        case .speaking: return "speaker.wave.2.fill"
        case .muted: return "mic.slash"
        }
    }

    private var phaseLabel: String {
        switch phase {
        case .listening:
            return speech.transcribedText.isEmpty ? "In ascolto... parla pure" : speech.transcribedText
        case .thinking:
            return "Sto elaborando la risposta..."
        case .speaking:
            return "Tocca la sfera per interrompere"
        case .muted:
            return "Microfono disattivato"
        }
    }

    private func startListeningCycle() {
        phase = .listening
        speech.startRecording {
            let spoken = speech.transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !spoken.isEmpty {
                processSpokenQuery(spoken)
            }
        }
    }

    private func processSpokenQuery(_ query: String) {
        speech.stopRecording()
        userTranscript = query
        assistantReply = ""
        phase = .thinking

        activeTask?.cancel()
        activeTask = Task {
            let messages = [
                LLMRequestMessage(
                    role: "system",
                    text: settings.composeSystemPrompt() + "\nRispondi in modo naturale, conciso e discorsivo adatto alla lettura vocale senza blocchi di codice complessi.",
                    imageBase64List: []
                ),
                LLMRequestMessage(role: "user", text: query, imageBase64List: [])
            ]

            var accumulated = ""
            do {
                for try await delta in FreeLLMService.shared.streamCompletion(
                    messages: messages,
                    modelId: settings.selectedModelId,
                    baseURL: settings.baseURL,
                    apiKey: settings.apiKey,
                    temperature: settings.temperature,
                    maxTokens: 1024,
                    stream: settings.enableStreaming
                ) {
                    if case .content(let chunk) = delta {
                        accumulated += chunk
                        assistantReply = accumulated
                    }
                }

                guard !Task.isCancelled, !accumulated.isEmpty else { return }
                onAppendConversationTurn(query, accumulated)

                phase = .speaking
                speech.speak(
                    text: accumulated,
                    voiceIdentifier: settings.voiceIdentifier,
                    rate: settings.speechRate
                ) {
                    if phase == .speaking {
                        startListeningCycle()
                    }
                }
            } catch {
                if !Task.isCancelled {
                    assistantReply = error.localizedDescription
                    phase = .listening
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled, phase == .listening else { return }
                    startListeningCycle()
                }
            }
        }
    }

    private func cleanupAndDismiss() {
        activeTask?.cancel()
        speech.stopRecording()
        speech.stopSpeaking()
        dismiss()
    }
}
