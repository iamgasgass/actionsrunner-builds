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
        precondition(AutomaticFileGeneration.recommendedMaxTokens(for: imageRequest) == 16_384)
        let pdfRequest = AutomaticFileGeneration.detectRequest(in: "Mi fai un PDF con un report")!
        precondition(AutomaticFileGeneration.systemInstruction(for: pdfRequest).contains("content-encoding: utf-8"))
        precondition(AutomaticFileGeneration.recommendedMaxTokens(for: pdfRequest) == 8_192)
        let customBinaryRequest = AutomaticFileGeneration.detectRequest(in: "Crea un file .foo personalizzato")!
        precondition(AutomaticFileGeneration.systemInstruction(for: customBinaryRequest).contains("content-encoding: base64"))
        let zipRequest = AutomaticFileGeneration.detectRequest(in: "Crea un progetto iOS completo in ZIP")!
        precondition(AutomaticFileGeneration.systemInstruction(for: zipRequest).contains("=== BASE64 FILE:"))

        let binaryRaw = "File pronto.\n\(AutomaticFileGeneration.startMarker)\nfilename: pixel.png\nformat: custom\ncustom-extension: png\ncontent-encoding: base64\n\(AutomaticFileGeneration.contentMarker)\niVBORw0KGgo=\n\(AutomaticFileGeneration.endMarker)"
        guard let binaryPayload = AutomaticFileGeneration.parsePayload(from: binaryRaw) else { fatalError("Unable to parse binary payload") }
        precondition(binaryPayload.fileName == "pixel.png")
        precondition(binaryPayload.contentEncoding == "base64")
        precondition(binaryPayload.customExtension == "png")

        print("Automatic file generation smoke tests passed (\(tests.count) prompt cases + text/binary payload parsing)")
    }
}
