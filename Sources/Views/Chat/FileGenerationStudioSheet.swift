import SwiftUI
import UniformTypeIdentifiers

struct FileGenerationStudioSheet: View {
    let settings: AppSettings
    let initialPrompt: String

    @Environment(\.dismiss) private var dismiss
    @State private var prompt: String
    @State private var fileName = "liquidgpt-file"
    @State private var format: GeneratedFileFormat = .pdf
    @State private var customExtension = "txt"
    @State private var generatedContent = ""
    @State private var exportURL: URL?
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    init(settings: AppSettings, initialPrompt: String = "") {
        self.settings = settings
        self.initialPrompt = initialPrompt
        _prompt = State(initialValue: initialPrompt)
    }

    private var canGenerate: Bool {
        let hasPrompt = !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasName = !fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let extensionIsValid = format != .custom || (!customExtension.isEmpty && customExtension.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
        return hasPrompt && hasName && extensionIsValid && !isGenerating
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    introduction
                    requestEditor
                    formatPicker
                    fileNameEditor
                    generateButton

                    if let errorMessage {
                        messageBanner(errorMessage, isError: true)
                    }
                    if let infoMessage {
                        messageBanner(infoMessage, isError: false)
                    }
                    if !generatedContent.isEmpty {
                        resultEditor
                    }
                }
                .padding(16)
            }
            .background(AuroraGlassBackdrop(style: settings.glassBackdropStyle))
            .navigationTitle("Generatore File")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isGenerating)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "doc.badge.gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Crea un file pronto da condividere")
                        .font(.headline)
                    Text("Il modello prepara il contenuto; LiquidGPT lo converte nel formato selezionato.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("Puoi generare documenti, fogli di calcolo, presentazioni, e-book, codice e progetti ZIP multi-file.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .liquidGlass(cornerRadius: 18, interactive: false)
    }

    private var requestEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Cosa vuoi creare?", icon: "sparkles")
            ZStack(alignment: .topLeading) {
                if prompt.isEmpty {
                    Text("Descrivi il file in modo preciso. Esempio: crea un report delle vendite trimestrali con riepilogo, tabelle e conclusioni...")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 16)
                }
                TextEditor(text: $prompt)
                    .font(.subheadline)
                    .frame(minHeight: 125)
                    .scrollContentBackground(.hidden)
                    .padding(6)
            }
            .liquidGlass(cornerRadius: 16, interactive: true)
        }
    }

    private var formatPicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("Formato di uscita", icon: "square.grid.2x2")
            Picker("Formato", selection: $format) {
                ForEach(GeneratedFileFormat.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.menu)
            .tint(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .liquidGlass(cornerRadius: 14, interactive: true)

            Text(formatHelpText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: format) { _, _ in
            exportURL = nil
            errorMessage = nil
            infoMessage = nil
        }
    }

    private var formatHelpText: String {
        switch format {
        case .pdf: return "PDF A4 impaginato nativamente su iPhone."
        case .docx: return "Documento Word OOXML apribile con Microsoft Word, Pages e LibreOffice."
        case .xlsx: return "Foglio Excel OOXML creato dai dati CSV generati dal modello."
        case .pptx: return "Presentazione PowerPoint widescreen con diapositive e punti elenco."
        case .epub: return "E-book EPUB 3 con metadati, capitolo e indice."
        case .zip: return "Pacchetto ZIP con più file: il modello deve restituire sezioni === FILE: percorso/nome.ext ===."
        case .custom: return "Per formati testuali non elencati puoi specificare un'estensione personalizzata."
        case .json: return "Il JSON viene validato e formattato prima dell'esportazione."
        default: return "Il contenuto viene salvato con l'estensione nativa del formato selezionato."
        }
    }

    private var fileNameEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Nome del file", icon: "pencil.line")
            HStack(spacing: 8) {
                TextField("Nome file", text: $fileName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline)
                Text(".\(format == .custom ? customExtension : format.fileExtension)")
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .liquidGlass(cornerRadius: 14, interactive: true)

            if format == .custom {
                TextField("Estensione personalizzata (es. yaml, toml, tex)", text: $customExtension)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .liquidGlass(cornerRadius: 14, interactive: true)
            }
        }
        .onChange(of: fileName) { _, _ in exportURL = nil }
        .onChange(of: customExtension) { _, _ in exportURL = nil }
    }

    private var generateButton: some View {
        Button(action: generateFile) {
            HStack(spacing: 9) {
                if isGenerating {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "wand.and.stars")
                }
                Text(isGenerating ? "Generazione in corso..." : "Genera file .\(format == .custom ? customExtension : format.fileExtension)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !isGenerating {
                    Image(systemName: "arrow.right")
                        .font(.caption.bold())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(canGenerate ? Color.accentColor : Color.secondary.opacity(0.45), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canGenerate)
    }

    private var resultEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle("Contenuto generato", icon: "checkmark.seal.fill")
                Spacer()
                Text("\(generatedContent.count) caratteri")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }

            TextEditor(text: Binding(
                get: { generatedContent },
                set: { newValue in
                    generatedContent = newValue
                    exportURL = nil
                    infoMessage = "Contenuto modificato: aggiorna l'esportazione per condividere la versione corrente."
                }
            ))
            .font(.system(.caption, design: .monospaced))
            .frame(minHeight: 190)
            .scrollContentBackground(.hidden)
            .padding(8)
            .liquidGlass(cornerRadius: 14, interactive: true)
            .disabled(isGenerating)

            HStack(spacing: 10) {
                Button {
                    refreshExport()
                } label: {
                    Label("Aggiorna file", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)

                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Condividi", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.accentColor, in: Capsule())
                    }
                }
            }
        }
        .padding(14)
        .liquidGlass(cornerRadius: 18, interactive: false)
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
    }

    private func messageBanner(_ message: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(isError ? Color.orange : Color.accentColor)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background((isError ? Color.orange : Color.accentColor).opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func generateFile() {
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { return }

        isGenerating = true
        errorMessage = nil
        infoMessage = nil
        exportURL = nil
        generatedContent = ""

        let systemPrompt = """
        Sei un generatore professionale di file. Devi produrre il contenuto integrale, accurato e pronto all'uso del file richiesto. Non inventare risultati reali, non usare placeholder e non aggiungere introduzioni, commenti o spiegazioni fuori dal contenuto. Segui alla lettera il contratto di output indicato dall'utente. Se servono dati mancanti, usa assunzioni esplicite e ragionevoli nel contenuto.
        """
        let userPrompt = """
        RICHIESTA UTENTE:
        \(cleanPrompt)

        NOME FILE: \(fileName).\(format == .custom ? customExtension : format.fileExtension)
        FORMATO: \(format.title)

        CONTRATTO DI OUTPUT:
        \(format.outputInstructions)
        """
        let messages = [
            LLMRequestMessage(role: "system", text: systemPrompt, imageBase64List: []),
            LLMRequestMessage(role: "user", text: userPrompt, imageBase64List: [])
        ]

        Task { @MainActor in
            var response = ""
            do {
                for try await delta in FreeLLMService.shared.streamCompletion(
                    messages: messages,
                    modelId: settings.selectedModelId,
                    baseURL: settings.baseURL,
                    apiKey: settings.apiKey,
                    temperature: 0.25,
                    maxTokens: settings.maxTokens,
                    stream: settings.enableStreaming
                ) {
                    if case .content(let chunk) = delta {
                        response += chunk
                        generatedContent = response
                    }
                }

                let cleaned = Self.stripOuterCodeFence(response)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { throw LLMServiceError.emptyResponse }
                generatedContent = cleaned
                let url = try UniversalFileExporter.export(
                    content: cleaned,
                    format: format,
                    fileName: fileName,
                    customExtension: customExtension
                )
                exportURL = url
                infoMessage = "File creato correttamente: \(url.lastPathComponent)"
                HapticManager.shared.notify(.success, enabled: settings.hapticsEnabled)
                isGenerating = false
            } catch {
                errorMessage = error.localizedDescription
                isGenerating = false
                HapticManager.shared.notify(.error, enabled: settings.hapticsEnabled)
            }
        }
    }

    private func refreshExport() {
        do {
            exportURL = try UniversalFileExporter.export(
                content: generatedContent,
                format: format,
                fileName: fileName,
                customExtension: customExtension
            )
            infoMessage = "File aggiornato: \(exportURL?.lastPathComponent ?? "pronto")"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            exportURL = nil
        }
    }

    private nonisolated static func stripOuterCodeFence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("```"), let firstNewline = trimmed.firstIndex(of: "\n") else {
            return trimmed
        }
        let bodyStart = trimmed.index(after: firstNewline)
        let body = trimmed[bodyStart...]
        if let closing = body.range(of: "```", options: .backwards) {
            return String(body[..<closing.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return String(body).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
