import SwiftUI
import WebKit
import UIKit

public struct ArtifactWebView: UIViewRepresentable {
    public let artifact: ArtifactItem

    public init(artifact: ArtifactItem) {
        self.artifact = artifact
    }

    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        let html = Self.buildRenderableHTML(for: artifact)
        webView.loadHTMLString(html, baseURL: nil)
    }

    private static func buildRenderableHTML(for artifact: ArtifactItem) -> String {
        switch artifact.language {
        case .html:
            if artifact.code.lowercased().contains("<html") {
                return artifact.code
            }
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <style>
                body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; margin: 16px; background: #0b0f19; color: #f8fafc; }
              </style>
            </head>
            <body>\(artifact.code)</body>
            </html>
            """

        case .svg:
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <style>
                body { display: flex; justify-content: center; align-items: center; min-height: 92vh; margin: 0; background: #0b0f19; }
                svg { max-width: 92vw; max-height: 85vh; }
              </style>
            </head>
            <body>\(artifact.code)</body>
            </html>
            """

        default:
            let escaped = artifact.code
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <style>
                body { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; background: #0b0f19; color: #e2e8f0; padding: 16px; font-size: 13px; line-height: 1.5; white-space: pre-wrap; }
              </style>
            </head>
            <body>\(escaped)</body>
            </html>
            """
        }
    }
}

public struct CodingStudioView: View {
    @State public var artifact: ArtifactItem
    public let onIteratePrompt: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: Int = 0
    @State private var iterationPrompt: String = ""
    @State private var copiedBanner: Bool = false

    public init(artifact: ArtifactItem, onIteratePrompt: @escaping (String) -> Void) {
        _artifact = State(initialValue: artifact)
        self.onIteratePrompt = onIteratePrompt
        _selectedTab = State(initialValue: artifact.language.supportsLivePreview ? 0 : 1)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidMeshBackground()

                VStack(spacing: 12) {
                    Picker("Modalità", selection: $selectedTab) {
                        Text("Live Preview").tag(0)
                        Text("Codice Sorgente").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    Group {
                        if selectedTab == 0 {
                            ArtifactWebView(artifact: artifact)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                }
                        } else {
                            TextEditor(text: $artifact.code)
                                .font(.system(.footnote, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(12)
                                .liquidGlassSurface(cornerRadius: 18, tintOpacity: 0.08)
                        }
                    }
                    .padding(.horizontal)

                    HStack(spacing: 10) {
                        TextField("Modifica questo artifact con AI...", text: $iterationPrompt)
                            .textFieldStyle(.plain)
                            .font(.subheadline)

                        Button {
                            let req = iterationPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !req.isEmpty else { return }
                            let contextualPrompt = "Aggiorna questo codice \(artifact.language.rawValue) secondo la richiesta: \(req)\n\n```\(artifact.language.rawValue)\n\(artifact.code)\n```"
                            dismiss()
                            onIteratePrompt(contextualPrompt)
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.cyan)
                        }
                        .disabled(iterationPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlassSurface(cornerRadius: 20, tintOpacity: 0.14)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
            }
            .navigationTitle("Coding Studio • \(artifact.language.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = artifact.code
                        copiedBanner = true
                    } label: {
                        Image(systemName: copiedBanner ? "checkmark" : "doc.on.doc")
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
