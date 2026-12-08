import SwiftUI
import AVFoundation

struct SettingsView: View {
    let settings: AppSettings
    let threads: [ChatThread]
    @Binding var isServerReachable: Bool
    let onRefreshModels: () async -> (count: Int, latencyMs: Int, error: String?)
    let onClearAllHistory: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isTestingConnection = false
    @State private var connectionBanner: (success: Bool, text: String)? = nil
    @State private var showClearAlert = false
    @State private var showSetupGuide = false

    private var availableVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.starts(with: "it") || $0.language.starts(with: "en")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                // 1. Classic Zero-Key & optional provider endpoints
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Endpoint Base URL")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextField("https://text.pollinations.ai/openai", text: Bindable(settings).baseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.subheadline.monospaced())
                    }

                    // Classic Zero-Key comes first; credentialed provider presets remain optional.
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            presetButton("Classic API (Zero-Key)", url: AppSettings.defaultRouterEndpoint)
                            presetButton("OpenRouter (:free)", url: "https://openrouter.ai/api/v1")
                            presetButton("Google AI Studio", url: "https://generativelanguage.googleapis.com/v1beta/openai")
                            presetButton("Groq", url: "https://api.groq.com/openai/v1")
                            presetButton("NVIDIA NIM", url: "https://integrate.api.nvidia.com/v1")
                            presetButton("Mistral", url: "https://api.mistral.ai/v1")
                            presetButton("FreeLLMAPI (:3001)", url: "http://localhost:3001/v1")
                        }
                    }

                    SecureField("API Key (lascia vuoto per Classic Zero-Key)", text: Bindable(settings).apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())

                    if FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey) {
                        Text("Classic Zero-Key è senza chiave e usa openai-fast (solo testo). Il catalogo di 436 voci resta consultabile, ma non trasforma Classic API in un gateway per tutti i provider; per usare modelli diversi o inviare immagini configura l'endpoint e la chiave del provider.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task {
                            isTestingConnection = true
                            let result = await onRefreshModels()
                            isTestingConnection = false
                            if let err = result.error {
                                isServerReachable = false
                                connectionBanner = (false, err)
                                HapticManager.shared.notify(.error, enabled: settings.hapticsEnabled)
                            } else {
                                isServerReachable = true
                                if FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey) {
                                    connectionBanner = (true, "Classic API raggiungibile (\(result.latencyMs) ms). Backend Zero-Key: openai-fast; catalogo locale: \(result.count) voci.")
                                } else {
                                    connectionBanner = (true, "Connesso! \(result.count) modelli nel catalogo (\(result.latencyMs) ms)")
                                }
                                HapticManager.shared.notify(.success, enabled: settings.hapticsEnabled)
                            }
                        }
                    } label: {
                        HStack {
                            if isTestingConnection {
                                ProgressView()
                                    .padding(.trailing, 6)
                            } else {
                                Image(systemName: "bolt.horizontal.circle.fill")
                            }
                            Text("Testa Connessione & Aggiorna Modelli")
                                .fontWeight(.semibold)
                        }
                    }

                    if let banner = connectionBanner {
                        HStack(spacing: 8) {
                            Image(systemName: banner.success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(banner.success ? .green : .orange)
                            Text(banner.text)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showSetupGuide.toggle()
                    } label: {
                        Label("Informazioni sugli endpoint", systemImage: "questionmark.circle")
                            .font(.subheadline)
                    }

                    if showSetupGuide {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("• Classic API (Zero-Key): usa https://text.pollinations.ai/openai direttamente da iPhone, senza Mac e senza API key. Il catalogo Classic attualmente espone openai-fast; la scelta di una delle 436 voci del catalogo non cambia il backend anonimo.")
                            Text("• Provider con chiave personale: scegli OpenRouter, Google AI Studio, Groq, NVIDIA NIM o Mistral e inserisci la chiave rilasciata dal relativo servizio.")
                            Text("• FreeLLMAPI locale: avvia il router sul computer e usa http://IP-DEL-COMPUTER:3001/v1 (non localhost su iPhone), insieme alla relativa chiave.")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Endpoint & Provider")
                }

                // 2. Custom Instructions
                Section {
                    Toggle("Abilita Istruzioni Personalizzate", isOn: Bindable(settings).customInstructionsEnabled)

                    if settings.customInstructionsEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Cosa vorresti che l'AI sapesse di te?")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextEditor(text: Bindable(settings).aboutUserPrompt)
                                .frame(minHeight: 74)
                                .font(.subheadline)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Come vorresti che l'AI rispondesse?")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextEditor(text: Bindable(settings).responseStylePrompt)
                                .frame(minHeight: 74)
                                .font(.subheadline)
                        }
                    }
                } header: {
                    Text("Personalizzazione")
                }

                // 3. Model Parameters
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Temperatura (Creatività)")
                            Spacer()
                            Text(String(format: "%.2f", settings.temperature))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Bindable(settings).temperature, in: 0.0...2.0, step: 0.05)
                    }

                    Picker("Max Token Risposta", selection: Bindable(settings).maxTokens) {
                        Text("1.024").tag(1024)
                        Text("2.048").tag(2048)
                        Text("4.096").tag(4096)
                        Text("8.192").tag(8192)
                        Text("16.384").tag(16384)
                    }

                    Toggle("Streaming Token in Tempo Reale", isOn: Bindable(settings).enableStreaming)
                    Toggle("Titoli Automatici Conversazioni", isOn: Bindable(settings).autoGenerateTitles)
                } header: {
                    Text("Parametri Modello")
                }

                // 4. Voice & Speech
                Section {
                    Picker("Voce Sintesi Vocale", selection: Bindable(settings).voiceIdentifier) {
                        Text("Automatica (Italiano)").tag("")
                        ForEach(availableVoices, id: \.identifier) { voice in
                            Text("\(voice.name) (\(voice.language))").tag(voice.identifier)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Velocità Voce")
                            Spacer()
                            Text(String(format: "%.2fx", settings.speechRate * 1.9))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Bindable(settings).speechRate, in: 0.35...0.68, step: 0.02)
                    }
                } header: {
                    Text("Voce & Audio")
                }

                // 5. Appearance & Liquid Glass
                Section {
                    Picker("Tema", selection: Bindable(settings).appearanceMode) {
                        Text("Sistema").tag(0)
                        Text("Chiaro").tag(1)
                        Text("Scuro").tag(2)
                    }

                    Picker("Sfondo Liquid Glass", selection: Bindable(settings).glassBackdropStyle) {
                        Text("Aurora Mesh").tag(0)
                        Text("Pure Glass").tag(1)
                        Text("Obsidian").tag(2)
                    }

                    Toggle("Feedback Aptico", isOn: Bindable(settings).hapticsEnabled)
                } header: {
                    Text("Aspetto & Liquid Glass")
                }

                // 6. Data Management
                Section {
                    if !threads.isEmpty {
                        ShareLink(item: exportHistoryJSON()) {
                            Label("Esporta Cronologia Chat (JSON)", systemImage: "square.and.arrow.up")
                        }
                    }

                    Button(role: .destructive) {
                        showClearAlert = true
                    } label: {
                        Label("Elimina Tutte le Chat", systemImage: "trash")
                    }
                } header: {
                    Text("Dati & Cronologia")
                }
            }
            .navigationTitle("Impostazioni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Eliminare tutte le chat?", isPresented: $showClearAlert) {
                Button("Annulla", role: .cancel) {}
                Button("Elimina tutto", role: .destructive) {
                    onClearAllHistory()
                }
            } message: {
                Text("Questa azione rimuoverà permanentemente tutte le conversazioni salvate sul dispositivo.")
            }
        }
    }

    private func presetButton(_ label: String, url: String) -> some View {
        Button(label) {
            settings.baseURL = url
            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .buttonStyle(.plain)
    }

    private func exportHistoryJSON() -> String {
        let exported: [[String: Any]] = threads.map { t in
            [
                "id": t.id.uuidString,
                "title": t.title,
                "model": t.modelId,
                "createdAt": ISO8601DateFormatter().string(from: t.createdAt),
                "messages": t.sortedMessages.map { m in
                    [
                        "role": m.roleRaw,
                        "content": m.content,
                        "reasoning": m.reasoningContent
                    ]
                }
            ]
        }
        if let data = try? JSONSerialization.data(withJSONObject: exported, options: .prettyPrinted),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "[]"
    }
}
