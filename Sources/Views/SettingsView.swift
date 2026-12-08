import SwiftUI

public struct SettingsView: View {
    @Bindable public var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var serverInput: String = ""
    @State private var apiKeyInput: String = ""
    @State private var systemPromptInput: String = ""
    @State private var isTestingConnection: Bool = false

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Endpoint Server FreeLLMAPI")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        TextField("http://localhost:3000/v1", text: $serverInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.system(.body, design: .monospaced))
                    }

                    SecureField("API Key (opzionale per server locale)", text: $apiKeyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack {
                        Button {
                            saveFields()
                            Task {
                                isTestingConnection = true
                                await store.refreshLiveCatalog()
                                isTestingConnection = false
                            }
                        } label: {
                            HStack {
                                if isTestingConnection {
                                    ProgressView()
                                } else {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                }
                                Text("Verifica Connessione & Sincronizza Modelli")
                            }
                        }

                        Spacer()

                        if let reachable = store.serverReachable {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(reachable ? Color.green : Color.red)
                                    .frame(width: 8, height: 8)
                                if let ping = store.lastPingMs, reachable {
                                    Text("\(ping) ms")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.green)
                                } else {
                                    Text(reachable ? "Online" : "Offline")
                                        .font(.caption)
                                        .foregroundStyle(reachable ? .green : .red)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Server FreeLLMAPI (/v1)")
                } footer: {
                    Text("Predefinito: http://localhost:3000/v1. Puoi inserire l'IP locale del tuo Mac/PC (es. http://192.168.1.50:3000/v1) o un URL HTTPS pubblico; il suffisso /v1 viene normalizzato automaticamente.")
                }

                Section("Generazione & Studio") {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Temperatura Creativa")
                            Spacer()
                            Text(String(format: "%.2f", store.config.temperature))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { store.config.temperature },
                                set: { val in store.updateConfig { $0.temperature = val } }
                            ),
                            in: 0.0...1.5,
                            step: 0.05
                        )
                    }

                    Toggle("Apri Coding Studio automaticamente su HTML/SVG", isOn: Binding(
                        get: { store.config.autoOpenCodingStudio },
                        set: { val in store.updateConfig { $0.autoOpenCodingStudio = val } }
                    ))

                    Toggle("Sintesi vocale automatica in Voice Mode", isOn: Binding(
                        get: { store.config.voiceAutoSpeak },
                        set: { val in store.updateConfig { $0.voiceAutoSpeak = val } }
                    ))
                }

                Section("System Prompt") {
                    TextEditor(text: $systemPromptInput)
                        .frame(minHeight: 96)
                        .font(.footnote)
                }

                Section("Manutenzione") {
                    Button(role: .destructive) {
                        store.clearAllConversations()
                    } label: {
                        Label("Elimina Tutte le Conversazioni", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Impostazioni LiquidGPT v12")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") {
                        saveFields()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                serverInput = store.config.serverBaseURL
                apiKeyInput = store.config.apiKey
                systemPromptInput = store.config.systemPrompt
            }
        }
        .preferredColorScheme(.dark)
    }

    private func saveFields() {
        store.updateConfig { cfg in
            cfg.serverBaseURL = serverInput
            cfg.apiKey = apiKeyInput
            cfg.systemPrompt = systemPromptInput
        }
        serverInput = store.config.serverBaseURL
    }
}
