import Foundation

enum GeneratedFileFormat: String {
    case custom, txt, zip, pptx, xlsx, pdf, docx, epub, html, json, csv, python, swift, javascript, svg, markdown, mermaid
    var fileExtension: String {
        switch self {
        case .custom: return "txt"
        case .python: return "py"
        case .javascript: return "js"
        case .markdown: return "md"
        case .mermaid: return "mmd"
        default: return rawValue
        }
    }
}

@main
struct SmokeTest {
    static func main() {
        let tests: [(String, String?)] = [
            ("Crea un PDF con un report trimestrale", "pdf"),
            ("Mi fai un PDF con il report vendite?", "pdf"),
            ("Voglio una tabella Excel con le vendite", "xlsx"),
            ("Un PDF della relazione annuale", "pdf"),
            ("Il mio CV in Word", "docx"),
            ("Genera il report-final.xlsx con i dati", "xlsx"),
            ("Preparami un documento Word chiamato offerta", "docx"),
            ("Genera un progetto completo in ZIP", "zip"),
            ("Creo un archivio ZIP per il progetto SwiftUI e le istruzioni GitHub", "zip"),
            ("Creo un archivio ZIP con il progetto SwiftUI, i file 'build.yml' e 'project.yml' e le istruzioni per pubblicarlo su GitHub", "zip"),
            ("Create a SwiftUI project with main.swift, project.yml and build.yml", "zip"),
            ("Crea il file project.yml con le impostazioni del progetto", "yml"),
            ("Crea un'app iOS completa", "zip"),
            ("Sviluppami un'app iOS per la gestione ordini", "zip"),
            ("Crea un logo per il progetto", "svg"),
            ("Create a .json file with sample settings", "json"),
            ("Crea un file .dxf con una pianta tecnica", "dxf"),
            ("Crea un file .foo personalizzato", "foo"),
            ("Write a Swift file for a small parser", "swift"),
            ("Create a Python program to parse CSV", "py"),
            ("Crea un'immagine PNG di un gatto", "png"),
            ("Genera un file audio", "mp3"),
            ("Crea un video MP4", "mp4"),
            ("Trasforma questo testo in Word", "docx"),
            ("Salva questo testo come PDF", "pdf"),
            ("Download this as a PDF", "pdf"),
            ("Crea una pagina web con portfolio", "html"),
            ("Crea un diagramma Mermaid", "mmd"),
            ("Come posso creare un file PDF?", nil),
            ("Non creare un file, spiegami soltanto", nil),
            ("Please explain how to create a PDF", nil),
            ("A cosa serve example.com?", nil),
            ("Il PDF è allegato alla mail", nil),
            ("Perché il documento è in PDF?", nil)
        ]
        for (prompt, expected) in tests {
            let actual = AutomaticFileGeneration.detectRequest(in: prompt)?.fileExtension
            precondition(actual == expected, "Prompt: \(prompt), expected: \(String(describing: expected)), got: \(String(describing: actual))")
        }

        let textRaw = "Ho preparato il documento.\n\(AutomaticFileGeneration.startMarker)\nfilename: report.pdf\nformat: pdf\ncustom-extension: (vuoto)\ncontent-encoding: utf-8\n\(AutomaticFileGeneration.contentMarker)\n# Relazione\nTesto del report\n\(AutomaticFileGeneration.endMarker)"
        guard let textPayload = AutomaticFileGeneration.parsePayload(from: textRaw) else { fatalError("Unable to parse text payload") }
        precondition(textPayload.fileName == "report.pdf")
        precondition(textPayload.formatID == "pdf")
        precondition(textPayload.contentEncoding == "utf-8")
        precondition(textPayload.content.contains("# Relazione"))
        precondition(textPayload.assistantText == "Ho preparato il documento.")
        precondition(AutomaticFileGeneration.visibleAssistantText(from: textRaw) == "Ho preparato il documento.")

        let imageRequest = AutomaticFileGeneration.detectRequest(in: "Crea un'immagine PNG di una montagna")!
        precondition(AutomaticFileGeneration.systemInstruction(for: imageRequest).contains("content-encoding: base64"))
        precondition(AutomaticFileGeneration.systemInstruction(for: imageRequest).contains("Non omettere però intestazione"))
        precondition(AutomaticFileGeneration.recommendedMaxTokens(for: imageRequest) == 2_048)
        let pdfRequest = AutomaticFileGeneration.detectRequest(in: "Mi fai un PDF con un report")!
        precondition(AutomaticFileGeneration.systemInstruction(for: pdfRequest).contains("content-encoding: utf-8"))
        precondition(AutomaticFileGeneration.recommendedMaxTokens(for: pdfRequest) == 2_048)
        let customBinaryRequest = AutomaticFileGeneration.detectRequest(in: "Crea un file .foo personalizzato")!
        precondition(AutomaticFileGeneration.systemInstruction(for: customBinaryRequest).contains("content-encoding: base64"))
        let zipRequest = AutomaticFileGeneration.detectRequest(in: "Crea un progetto iOS completo in ZIP")!
        precondition(AutomaticFileGeneration.systemInstruction(for: zipRequest).contains("=== BASE64 FILE:"))
        precondition(AutomaticFileGeneration.recommendedMaxTokens(for: zipRequest) == 2_048)
        precondition(AutomaticFileGeneration.recoveryAttempts(for: zipRequest) == 5)
        let partialZipResponse = "\(AutomaticFileGeneration.startMarker)\nfilename: progetto.zip\nformat: zip\ncontent-encoding: utf-8\n\(AutomaticFileGeneration.contentMarker)\n=== FILE: README.md ===\n# Progetto"
        let continuation = AutomaticFileGeneration.recoveryInstruction(for: zipRequest, previousResponse: partialZipResponse, attempt: 1)
        precondition(continuation.contains("CONTINUAZIONE OBBLIGATORIA"))
        precondition(continuation.contains(AutomaticFileGeneration.endMarker))
        let completedZipResponse = partialZipResponse + "\n=== FILE: project.yml ===\nname: Demo\n=== FILE: .github/workflows/build.yml ===\non: push\n" + AutomaticFileGeneration.endMarker
        guard let recoveredZipPayload = AutomaticFileGeneration.parsePayload(from: completedZipResponse) else {
            fatalError("Unable to parse a ZIP payload completed across continuation passes")
        }
        precondition(recoveredZipPayload.formatID == "zip")
        precondition(recoveredZipPayload.content.contains("project.yml"))

        // Some FREE endpoints return a valid file manifest but omit our envelope.
        // ZIP fallback is accepted only when real per-file markers are present.
        let unwrappedZip = "Ecco il progetto richiesto.\n=== FILE: README.md ===\n# LiquidGPT\n=== FILE: project.yml ===\nname: LiquidGPT\n=== FILE: .github/workflows/build.yml ===\non: push"
        guard let unwrappedZipPayload = AutomaticFileGeneration.parsePayload(from: unwrappedZip, expectedRequest: zipRequest) else {
            fatalError("Unable to recover an unwrapped ZIP manifest")
        }
        precondition(unwrappedZipPayload.formatID == "zip")
        precondition(unwrappedZipPayload.content.contains("build.yml"))
        precondition(AutomaticFileGeneration.parsePayload(from: "Risposta descrittiva senza file manifest", expectedRequest: zipRequest) == nil)

        // The user's actual SwiftUI/GitHub prompt must not produce an archive that
        // merely mentions project.yml/build.yml in prose: every required file must
        // have a real manifest entry before the ZIP is exported.
        let exactGitHubPrompt = "Creo un archivio ZIP con il progetto SwiftUI, i file 'build.yml' e 'project.yml' e le istruzioni per pubblicarlo su GitHub"
        let exactGitHubRequest = AutomaticFileGeneration.detectRequest(in: exactGitHubPrompt)!
        precondition(exactGitHubRequest.fileExtension == "zip")
        precondition(exactGitHubRequest.requiredFilePaths.contains(".github/workflows/build.yml"))
        precondition(exactGitHubRequest.requiredFilePaths.contains("project.yml"))
        precondition(exactGitHubRequest.requiredFilePaths.contains("README.md"))
        precondition(exactGitHubRequest.requiredFilePaths.contains("*.swift"))

        let completeGitHubManifest = """
        <<<LIQUIDGPT_FILE_V1>>>
        filename: liquidgpt-swiftui.zip
        format: zip
        custom-extension: (vuoto)
        content-encoding: utf-8
        <<<LIQUIDGPT_CONTENT>>>
        === FILE: README.md ===
        # Pubblicazione su GitHub
        === FILE: project.yml ===
        name: LiquidGPT
        === FILE: .github/workflows/build.yml ===
        on: push
        === FILE: Sources/LiquidGPTApp.swift ===
        import SwiftUI
        @main struct LiquidGPTApp: App { var body: some Scene { WindowGroup { ContentView() } } }
        <<<END_LIQUIDGPT_FILE_V1>>>
        """
        guard let completeGitHubPayload = AutomaticFileGeneration.parsePayload(from: completeGitHubManifest, expectedRequest: exactGitHubRequest) else {
            fatalError("A complete SwiftUI/GitHub ZIP manifest was rejected")
        }
        precondition(completeGitHubPayload.content.contains(".github/workflows/build.yml"))

        let incompleteGitHubManifest = completeGitHubManifest
            .replacingOccurrences(of: "=== FILE: .github/workflows/build.yml ===\non: push\n", with: "")
        precondition(AutomaticFileGeneration.parsePayload(from: incompleteGitHubManifest, expectedRequest: exactGitHubRequest) == nil)
        let misplacedWorkflowManifest = completeGitHubManifest
            .replacingOccurrences(of: "=== FILE: .github/workflows/build.yml ===\non: push\n", with: "=== FILE: build.yml ===\non: push\n")
        precondition(AutomaticFileGeneration.parsePayload(from: misplacedWorkflowManifest, expectedRequest: exactGitHubRequest) == nil)
        let emptySwiftSourceManifest = completeGitHubManifest
            .replacingOccurrences(of: "=== FILE: Sources/LiquidGPTApp.swift ===\nimport SwiftUI\n@main struct LiquidGPTApp: App { var body: some Scene { WindowGroup { ContentView() } } }\n", with: "=== FILE: Sources/LiquidGPTApp.swift ===\n\n")
        precondition(AutomaticFileGeneration.parsePayload(from: emptySwiftSourceManifest, expectedRequest: exactGitHubRequest) == nil)

        let completeGitHubUnwrapped = """
        === FILE: README.md ===
        # Pubblicazione
        === FILE: project.yml ===
        name: LiquidGPT
        === FILE: .github/workflows/build.yml ===
        on: push
        === FILE: Sources/LiquidGPTApp.swift ===
        import SwiftUI
        """
        guard AutomaticFileGeneration.parsePayload(from: completeGitHubUnwrapped, expectedRequest: exactGitHubRequest) != nil else {
            fatalError("A complete unwrapped SwiftUI/GitHub manifest was rejected")
        }
        let incompleteGitHubUnwrapped = completeGitHubUnwrapped.replacingOccurrences(of: "=== FILE: .github/workflows/build.yml ===\non: push\n", with: "")
        precondition(AutomaticFileGeneration.parsePayload(from: incompleteGitHubUnwrapped, expectedRequest: exactGitHubRequest) == nil)
        let misplacedWorkflowUnwrapped = completeGitHubUnwrapped.replacingOccurrences(of: "=== FILE: .github/workflows/build.yml ===\non: push\n", with: "=== FILE: build.yml ===\non: push\n")
        precondition(AutomaticFileGeneration.parsePayload(from: misplacedWorkflowUnwrapped, expectedRequest: exactGitHubRequest) == nil)

        // Text documents can safely fall back to the provider's plain response.
        let unwrappedPDF = "```markdown\n# Report\n\nContenuto completo del report.\n```"
        guard let unwrappedPDFPayload = AutomaticFileGeneration.parsePayload(from: unwrappedPDF, expectedRequest: pdfRequest) else {
            fatalError("Unable to recover a plain-text PDF payload")
        }
        precondition(unwrappedPDFPayload.content.contains("# Report"))
        precondition(AutomaticFileGeneration.parsePayload(from: "iVBORw0KGgo=", expectedRequest: imageRequest) == nil)

        let malformedRetry = AutomaticFileGeneration.recoveryInstruction(for: zipRequest, previousResponse: "Risposta descrittiva senza protocollo", attempt: 2)
        precondition(malformedRetry.contains("CORREZIONE DELLA RISPOSTA FILE"))

        let binaryRaw = "File pronto.\n\(AutomaticFileGeneration.startMarker)\nfilename: pixel.png\nformat: custom\ncustom-extension: png\ncontent-encoding: base64\n\(AutomaticFileGeneration.contentMarker)\niVBORw0KGgo=\n\(AutomaticFileGeneration.endMarker)"
        guard let binaryPayload = AutomaticFileGeneration.parsePayload(from: binaryRaw) else { fatalError("Unable to parse binary payload") }
        precondition(binaryPayload.fileName == "pixel.png")
        precondition(binaryPayload.contentEncoding == "base64")
        precondition(binaryPayload.customExtension == "png")

        print("Automatic file generation smoke tests passed (\(tests.count) prompt cases + text/binary parsing + ZIP file requirements + bounded recovery)")
    }
}
