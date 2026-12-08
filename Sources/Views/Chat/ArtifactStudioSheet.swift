import SwiftUI
import WebKit

struct ArtifactVersion: Identifiable, Hashable {
    let id = UUID()
    let number: Int
    let title: String
    let code: String
    let timestamp: Date
}

enum ArtifactPreviewKind {
    case html
    case reactJSX
    case svg
    case mermaid
    case markdown
    case codeOnly

    static func detect(language: String, code: String) -> ArtifactPreviewKind {
        let lang = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if lang == "html" || lang == "htm" || trimmedCode.hasPrefix("<!doctype html") || trimmedCode.hasPrefix("<html") {
            return .html
        }
        if lang == "jsx" || lang == "tsx" || lang == "react" {
            return .reactJSX
        }
        if lang == "svg" || trimmedCode.hasPrefix("<svg") {
            return .svg
        }
        if lang == "mermaid" {
            return .mermaid
        }
        if lang == "markdown" || lang == "md" {
            return .markdown
        }
        return .codeOnly
    }

    var supportsLivePreview: Bool {
        self != .codeOnly
    }

    var badgeTitle: String {
        switch self {
        case .html: return "Web App HTML"
        case .reactJSX: return "React UI"
        case .svg: return "Grafica SVG"
        case .mermaid: return "Diagramma Mermaid"
        case .markdown: return "Documento"
        case .codeOnly: return "Codice Sorgente"
        }
    }

    var fileExtension: String {
        switch self {
        case .html: return "html"
        case .reactJSX: return "tsx"
        case .svg: return "svg"
        case .mermaid: return "mmd"
        case .markdown: return "md"
        case .codeOnly: return "txt"
        }
    }
}

struct ArtifactStudioSheet: View {
    let initialLanguage: String
    let initialCode: String
    let settings: AppSettings

    @Environment(\.dismiss) private var dismiss
    @State private var versions: [ArtifactVersion]
    @State private var selectedVersionIndex: Int = 0
    @State private var selectedTab: Int // 0 = Anteprima, 1 = Codice
    @State private var darkCanvas = true
    @State private var copied = false

    // In-place AI Iteration (Claude Artifacts style)
    @State private var editInstruction = ""
    @State private var isIterating = false
    @State private var iterationError: String? = nil

    init(language: String, code: String, settings: AppSettings) {
        self.initialLanguage = language
        self.initialCode = code
        self.settings = settings
        let kind = ArtifactPreviewKind.detect(language: language, code: code)
        _versions = State(initialValue: [
            ArtifactVersion(
                number: 1,
                title: "Versione iniziale",
                code: code,
                timestamp: Date()
            )
        ])
        _selectedTab = State(initialValue: kind.supportsLivePreview ? 0 : 1)
    }

    private var currentVersion: ArtifactVersion {
        let safeIdx = min(max(0, selectedVersionIndex), versions.count - 1)
        return versions[safeIdx]
    }

    private var previewKind: ArtifactPreviewKind {
        ArtifactPreviewKind.detect(language: initialLanguage, code: currentVersion.code)
    }

    private var resolvedExtension: String {
        let lang = initialLanguage.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch lang {
        case "swift": return "swift"
        case "python", "py": return "py"
        case "javascript", "js": return "js"
        case "typescript", "ts": return "ts"
        case "jsx": return "jsx"
        case "tsx", "react": return "tsx"
        case "html", "htm": return "html"
        case "css": return "css"
        case "json": return "json"
        case "svg": return "svg"
        case "mermaid": return "mmd"
        case "sql": return "sql"
        case "bash", "sh", "zsh": return "sh"
        case "rust", "rs": return "rs"
        case "cpp", "c++": return "cpp"
        case "c": return "c"
        case "java": return "java"
        case "kotlin", "kt": return "kt"
        case "markdown", "md": return "md"
        default: return previewKind.fileExtension
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Top Artifact Control Header (Segmented Preview/Code + Version Pill)
                artifactControlHeader

                Divider().opacity(0.3)

                // Main Content Stage
                if selectedTab == 0 {
                    if previewKind.supportsLivePreview {
                        ZStack(alignment: .topTrailing) {
                            ArtifactWebView(
                                kind: previewKind,
                                code: currentVersion.code,
                                darkCanvas: darkCanvas
                            )
                            .id("\(currentVersion.id)-\(darkCanvas)")

                            // Canvas Theme Toggle Pill
                            Button {
                                darkCanvas.toggle()
                                HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                            } label: {
                                Image(systemName: darkCanvas ? "moon.fill" : "sun.max.fill")
                                    .font(.caption.bold())
                                    .padding(9)
                                    .liquidGlassCircle(interactive: true)
                            }
                            .buttonStyle(.plain)
                            .padding(12)
                        }
                    } else {
                        unsupportedPreviewBanner
                    }
                } else {
                    codeInspectorView
                }

                // Error toast if iteration failed
                if let iterationError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(iterationError)
                            .font(.caption)
                            .lineLimit(2)
                        Spacer()
                        Button("OK") { self.iterationError = nil }
                            .font(.caption.bold())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.orange.opacity(0.14))
                }

                // Bottom Claude-style "Iterate on Artifact" Bar
                artifactIterationBar
            }
            .background(AuroraGlassBackdrop(style: settings.glassBackdropStyle))
            .navigationTitle("Claude Artifact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = currentVersion.code
                        HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { copied = false }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }

                    if let fileURL = exportTemporaryFileURL() {
                        ShareLink(item: fileURL) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    } else {
                        ShareLink(item: currentVersion.code) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    private var artifactControlHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                // Segmented Switcher: Anteprima / Codice
                Picker("Modalità", selection: $selectedTab) {
                    Label("Anteprima", systemImage: "play.fill").tag(0)
                    Label("Codice", systemImage: "chevron.left.forwardslash.chevron.right").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)

                Spacer()

                // Version Selector Menu
                if versions.count > 1 {
                    Menu {
                        ForEach(Array(versions.enumerated()), id: \.element.id) { idx, ver in
                            Button {
                                selectedVersionIndex = idx
                            } label: {
                                HStack {
                                    Text("v\(ver.number) • \(ver.title)")
                                    if idx == selectedVersionIndex {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("v\(currentVersion.number)/\(versions.count)")
                                .font(.caption.monospaced().bold())
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .liquidGlassCapsule(interactive: true, tint: .accentColor)
                    }
                } else {
                    Text(initialLanguage.uppercased())
                        .font(.caption.monospaced().bold())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .liquidGlassCapsule(interactive: false)
                }
            }

            HStack {
                Label(previewKind.badgeTitle, systemImage: previewKind.supportsLivePreview ? "sparkles" : "doc.text")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(currentVersion.code.components(separatedBy: "\n").count) righe • .\(resolvedExtension)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var codeInspectorView: some View {
        let lines = currentVersion.code.components(separatedBy: "\n")
        return ScrollView([.vertical, .horizontal]) {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .frame(width: 34, alignment: .trailing)
                            .selectabilityDisabled()

                        Text(line.isEmpty ? " " : line)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(14)
        }
    }

    private var unsupportedPreviewBanner: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "terminal.fill")
                .font(.system(size: 36))
                .foregroundStyle(Color.accentColor)
            Text("Artifact Codice (\(initialLanguage.uppercased()))")
                .font(.headline)
            Text("Questo linguaggio richiede compilazione nativa o runtime esterno. Passa alla scheda Codice per ispezionare, copiare o esportare il file .\(resolvedExtension).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button("Apri Codice Sorgente") {
                selectedTab = 1
            }
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.accentColor, in: Capsule())
            Spacer()
        }
    }

    private var artifactIterationBar: some View {
        HStack(spacing: 8) {
            TextField("Chiedi modifiche all'artifact (es. aggiungi dark mode, animazioni)...", text: $editInstruction)
                .font(.subheadline)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .liquidGlass(cornerRadius: 20, interactive: true)
                .disabled(isIterating)

            Button {
                iterateArtifact()
            } label: {
                if isIterating {
                    ProgressView()
                        .frame(width: 38, height: 38)
                        .liquidGlassCircle(interactive: false)
                } else {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(
                            editInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? Color.secondary.opacity(0.4)
                            : Color.accentColor,
                            in: Circle()
                        )
                }
            }
            .buttonStyle(.plain)
            .disabled(isIterating || editInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func iterateArtifact() {
        let instruction = editInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }

        isIterating = true
        iterationError = nil
        editInstruction = ""

        let prompt = """
        Modifica questo artifact esistente (linguaggio: \(initialLanguage)) applicando esattamente questa richiesta:
        "\(instruction)"

        REGOLE TASSATIVE:
        - Restituisci SOLO il codice completo e aggiornato racchiuso in un unico blocco ```\(initialLanguage) ... ```.
        - Non scrivere spiegazioni fuori dal blocco codice e non usare placeholder.

        Codice attuale:
        ```\(initialLanguage)
        \(currentVersion.code)
        ```
        """

        let messages = [
            LLMRequestMessage(role: "user", text: prompt, imageBase64List: [])
        ]

        Task {
            var collected = ""
            do {
                for try await delta in FreeLLMService.shared.streamCompletion(
                    messages: messages,
                    modelId: settings.selectedModelId,
                    baseURL: settings.baseURL,
                    apiKey: settings.apiKey,
                    temperature: 0.35,
                    maxTokens: settings.maxTokens,
                    stream: settings.enableStreaming
                ) {
                    if case .content(let chunk) = delta {
                        collected += chunk
                    }
                }

                let extracted = Self.extractFencedCode(from: collected)
                guard !extracted.isEmpty else {
                    throw LLMServiceError.emptyResponse
                }

                let nextNum = versions.count + 1
                let newVer = ArtifactVersion(
                    number: nextNum,
                    title: String(instruction.prefix(28)),
                    code: extracted,
                    timestamp: Date()
                )
                versions.append(newVer)
                selectedVersionIndex = versions.count - 1
                if previewKind.supportsLivePreview {
                    selectedTab = 0
                }
                isIterating = false
                HapticManager.shared.notify(.success, enabled: settings.hapticsEnabled)
            } catch {
                isIterating = false
                iterationError = error.localizedDescription
                HapticManager.shared.notify(.error, enabled: settings.hapticsEnabled)
            }
        }
    }

    private nonisolated static func extractFencedCode(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstFence = trimmed.range(of: "```") else {
            return trimmed
        }
        let afterOpen = trimmed[firstFence.upperBound...]
        guard let newlineIdx = afterOpen.firstIndex(of: "\n") else {
            return trimmed
        }
        let bodyStart = afterOpen.index(after: newlineIdx)
        let body = afterOpen[bodyStart...]
        if let closeFence = body.range(of: "```", options: .backwards) {
            return String(body[..<closeFence.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return String(body).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func exportTemporaryFileURL() -> URL? {
        let fileName = "LiquidGPT-Artifact-v\(currentVersion.number).\(resolvedExtension)"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try currentVersion.code.write(to: tempURL, atomically: true, encoding: .utf8)
            return tempURL
        } catch {
            return nil
        }
    }
}

private extension View {
    @ViewBuilder
    func selectabilityDisabled() -> some View {
        if #available(iOS 15.0, *) {
            self.textSelection(.disabled)
        } else {
            self
        }
    }
}

// MARK: - Sandboxed WKWebView Live Artifact Renderer

struct ArtifactWebView: UIViewRepresentable {
    let kind: ArtifactPreviewKind
    let code: String
    let darkCanvas: Bool

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let html = buildHTMLDocument()
        webView.loadHTMLString(html, baseURL: nil)
    }

    private func buildHTMLDocument() -> String {
        let bg = darkCanvas ? "#0f1117" : "#f8fafc"
        let fg = darkCanvas ? "#f1f5f9" : "#0f172a"

        switch kind {
        case .html:
            if code.lowercased().contains("<html") {
                return code
            }
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
              <style>
                body { margin: 0; padding: 16px; font-family: -apple-system, BlinkMacSystemFont, sans-serif; background: \(bg); color: \(fg); }
              </style>
            </head>
            <body>
            \(code)
            </body>
            </html>
            """

        case .reactJSX:
            let escapedJSX = code
                .replacingOccurrences(of: "</script>", with: "<\\/script>")
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <script src="https://cdn.tailwindcss.com"></script>
              <script crossorigin src="https://unpkg.com/react@18/umd/react.production.min.js"></script>
              <script crossorigin src="https://unpkg.com/react-dom@18/umd/react-dom.production.min.js"></script>
              <script src="https://unpkg.com/@babel/standalone/babel.min.js"></script>
              <style>
                body { margin: 0; padding: 0; background: \(bg); color: \(fg); font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
              </style>
            </head>
            <body>
              <div id="root"></div>
              <pre id="err" style="display:none;color:#f87171;padding:16px;font-size:12px;white-space:pre-wrap;"></pre>
              <script type="text/babel">
                const { useState, useEffect, useMemo, useRef, useCallback } = React;
                try {
                  \(escapedJSX)
                  const rootEl = document.getElementById('root');
                  const candidate = typeof App !== 'undefined' ? App : (typeof Main !== 'undefined' ? Main : null);
                  if (candidate) {
                    ReactDOM.createRoot(rootEl).render(React.createElement(candidate));
                  }
                } catch (e) {
                  const errEl = document.getElementById('err');
                  errEl.style.display = 'block';
                  errEl.textContent = 'Errore Anteprima React: ' + e.message;
                }
              </script>
            </body>
            </html>
            """

        case .svg:
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <style>
                body {
                  margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
                  background: \(bg); padding: 20px; box-sizing: border-box;
                }
                svg { max-width: 100%; height: auto; }
              </style>
            </head>
            <body>\(code)</body>
            </html>
            """

        case .mermaid:
            let theme = darkCanvas ? "dark" : "default"
            let escapedMermaid = code
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
              <style>
                body {
                  margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
                  background: \(bg); color: \(fg); padding: 16px; box-sizing: border-box;
                }
              </style>
            </head>
            <body>
              <div class="mermaid">\(escapedMermaid)</div>
              <script>
                mermaid.initialize({ startOnLoad: true, theme: '\(theme)' });
              </script>
            </body>
            </html>
            """

        case .markdown, .codeOnly:
            let escaped = code
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <style>
                body { margin: 0; padding: 18px; background: \(bg); color: \(fg); font-family: -apple-system, BlinkMacSystemFont, sans-serif; line-height: 1.6; white-space: pre-wrap; }
              </style>
            </head>
            <body>\(escaped)</body>
            </html>
            """
        }
    }
}
