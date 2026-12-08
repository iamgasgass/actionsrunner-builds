import Foundation
import UIKit
import CoreText

// MARK: - Supported file formats

enum GeneratedFileFormat: String, CaseIterable, Identifiable {
    case txt
    case markdown
    case pdf
    case docx
    case xlsx
    case pptx
    case csv
    case json
    case html
    case css
    case javascript
    case python
    case swift
    case xml
    case svg
    case mermaid
    case rtf
    case epub
    case zip
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .txt: return "Testo (.txt)"
        case .markdown: return "Markdown (.md)"
        case .pdf: return "PDF (.pdf)"
        case .docx: return "Word (.docx)"
        case .xlsx: return "Excel (.xlsx)"
        case .pptx: return "PowerPoint (.pptx)"
        case .csv: return "CSV (.csv)"
        case .json: return "JSON (.json)"
        case .html: return "Pagina Web (.html)"
        case .css: return "CSS (.css)"
        case .javascript: return "JavaScript (.js)"
        case .python: return "Python (.py)"
        case .swift: return "Swift (.swift)"
        case .xml: return "XML (.xml)"
        case .svg: return "Immagine vettoriale (.svg)"
        case .mermaid: return "Diagramma Mermaid (.mmd)"
        case .rtf: return "Rich Text (.rtf)"
        case .epub: return "E-book (.epub)"
        case .zip: return "Archivio multi-file (.zip)"
        case .custom: return "Altro formato testuale"
        }
    }

    var fileExtension: String {
        switch self {
        case .txt: return "txt"
        case .markdown: return "md"
        case .pdf: return "pdf"
        case .docx: return "docx"
        case .xlsx: return "xlsx"
        case .pptx: return "pptx"
        case .csv: return "csv"
        case .json: return "json"
        case .html: return "html"
        case .css: return "css"
        case .javascript: return "js"
        case .python: return "py"
        case .swift: return "swift"
        case .xml: return "xml"
        case .svg: return "svg"
        case .mermaid: return "mmd"
        case .rtf: return "rtf"
        case .epub: return "epub"
        case .zip: return "zip"
        case .custom: return "txt"
        }
    }

    var icon: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .docx, .rtf: return "doc.text"
        case .xlsx, .csv: return "tablecells"
        case .pptx: return "rectangle.on.rectangle"
        case .epub: return "book"
        case .zip: return "archivebox"
        case .svg: return "scribble.variable"
        case .html, .css, .javascript, .python, .swift, .xml, .mermaid: return "chevron.left.forwardslash.chevron.right"
        default: return "doc"
        }
    }

    var outputInstructions: String {
        switch self {
        case .pdf:
            return "Scrivi il contenuto completo del documento in testo semplice ben strutturato, con titoli riconoscibili e paragrafi. Il testo verrà impaginato in un PDF A4. Non usare blocchi di codice o spiegazioni esterne."
        case .docx:
            return "Scrivi il contenuto completo per un documento Word: usa righe che iniziano con # per i titoli principali, ## per i sottotitoli e paragrafi normali per il testo. Non includere blocchi di codice o spiegazioni esterne."
        case .xlsx:
            return "Restituisci SOLO dati CSV validi con intestazioni nella prima riga. Usa la virgola come separatore, racchiudi tra doppi apici i campi che contengono virgole o a capo e raddoppia i doppi apici interni. Nessuna spiegazione o blocco Markdown."
        case .pptx:
            return "Crea una presentazione. Separa ogni diapositiva con una riga esatta: --- SLIDE ---. La prima riga di ogni diapositiva deve essere il titolo; le righe successive sono contenuti o punti elenco che iniziano con '- '. La prima diapositiva è la copertina. Non aggiungere spiegazioni esterne."
        case .epub:
            return "Scrivi il contenuto completo di un e-book con titolo, capitoli e paragrafi. Usa # per titolo e ## per capitoli. Non inserire blocchi di codice o spiegazioni esterne."
        case .zip:
            return "Crea un progetto composto da più file. Per ogni file usa una riga esatta nel formato === FILE: percorso/nome.ext === seguita dal contenuto completo del file. Ripeti per ogni file. Includi README.md e tutti i file necessari. Non aggiungere spiegazioni fuori dai blocchi-file. Non usare percorsi assoluti o .. nei nomi."
        case .json:
            return "Restituisci SOLO JSON valido, senza commenti, prefissi, suffissi o blocchi Markdown."
        case .csv:
            return "Restituisci SOLO CSV valido con intestazioni nella prima riga. Usa virgole come separatori e quoting RFC 4180 quando necessario."
        case .html:
            return "Restituisci un documento HTML5 completo e autonomo, includendo CSS e JavaScript necessari nello stesso file. Nessuna spiegazione e nessun blocco Markdown."
        case .svg:
            return "Restituisci SOLO un documento SVG completo e valido, con viewBox e grafica vettoriale. Nessuna spiegazione o blocco Markdown."
        case .markdown:
            return "Restituisci il documento Markdown completo, senza introduzioni o spiegazioni esterne."
        case .custom:
            return "Restituisci esclusivamente il contenuto completo del file testuale richiesto, nel formato indicato dall'estensione, senza spiegazioni esterne."
        default:
            return "Restituisci SOLO il contenuto completo del file nel linguaggio/formato selezionato, senza spiegazioni esterne e senza blocchi Markdown. Non usare placeholder."
        }
    }
}

// MARK: - Export errors

enum UniversalFileExportError: LocalizedError {
    case invalidFileName
    case invalidCustomExtension
    case invalidJSON
    case emptySpreadsheet
    case missingZipManifest
    case noValidZipFiles
    case invalidBinaryPayload
    case binaryPayloadTooLarge
    case fileWriteFailed

    var errorDescription: String? {
        switch self {
        case .invalidFileName: return "Inserisci un nome file valido."
        case .invalidCustomExtension: return "L'estensione personalizzata non è valida. Usa solo lettere e numeri."
        case .invalidJSON: return "Il modello non ha restituito JSON valido. Correggi il contenuto prima di esportare."
        case .emptySpreadsheet: return "Non ci sono righe CSV sufficienti per creare il foglio Excel."
        case .missingZipManifest: return "Per creare uno ZIP, il modello deve restituire i file nel formato === FILE: percorso/nome.ext ===."
        case .noValidZipFiles: return "Non è stato trovato nessun file valido da inserire nello ZIP."
        case .invalidBinaryPayload: return "Il modello non ha restituito dati Base64 validi per il file binario richiesto."
        case .binaryPayloadTooLarge: return "Il file binario generato supera il limite locale di 16 MB. Richiedi un file più piccolo o usa un servizio di generazione dedicato."
        case .fileWriteFailed: return "Non è stato possibile scrivere il file nella cartella temporanea."
        }
    }
}

// MARK: - Universal file exporter

@MainActor
enum UniversalFileExporter {
    static func exportAutomatically(_ payload: AutomaticFilePayload) throws -> URL {
        let filenameExtension = (payload.fileName as NSString).pathExtension.lowercased()
        let format = GeneratedFileFormat(rawValue: payload.formatID) ?? .custom
        let customExtension = payload.customExtension.isEmpty ? filenameExtension : payload.customExtension

        if payload.contentEncoding == "base64" {
            let compactBase64 = payload.content.filter { !$0.isWhitespace }
            guard let binaryData = Data(base64Encoded: compactBase64), !binaryData.isEmpty else {
                throw UniversalFileExportError.invalidBinaryPayload
            }
            guard binaryData.count <= 16 * 1024 * 1024 else {
                throw UniversalFileExportError.binaryPayloadTooLarge
            }
            return try writeGeneratedBinary(
                binaryData,
                fileName: payload.fileName,
                customExtension: customExtension
            )
        }

        return try export(
            content: payload.content,
            format: format,
            fileName: payload.fileName,
            customExtension: customExtension
        )
    }

    private static func writeGeneratedBinary(
        _ data: Data,
        fileName: String,
        customExtension: String
    ) throws -> URL {
        let baseName = sanitizedBaseName(fileName)
        let ext = customExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\n")).lowercased()
        guard !baseName.isEmpty,
              !ext.isEmpty,
              ext.count <= 16,
              ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            throw UniversalFileExportError.invalidCustomExtension
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("LiquidGPT-Generated", isDirectory: true)
        let url = directory.appendingPathComponent("\(baseName).\(ext)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw UniversalFileExportError.fileWriteFailed
        }
    }

    static func export(
        content: String,
        format: GeneratedFileFormat,
        fileName: String,
        customExtension: String
    ) throws -> URL {
        let baseName = sanitizedBaseName(fileName)
        guard !baseName.isEmpty else { throw UniversalFileExportError.invalidFileName }

        let ext: String
        if format == .custom {
            let clean = customExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\n")).lowercased()
            guard !clean.isEmpty, clean.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
                throw UniversalFileExportError.invalidCustomExtension
            }
            ext = clean
        } else {
            ext = format.fileExtension
        }

        let data: Data
        switch format {
        case .pdf:
            data = makePDF(from: content)
        case .docx:
            data = try makeDOCX(from: content)
        case .xlsx:
            data = try makeXLSX(from: content)
        case .pptx:
            data = try makePPTX(from: content)
        case .rtf:
            data = makeRTF(from: content)
        case .epub:
            data = try makeEPUB(from: content, title: baseName)
        case .zip:
            data = try makeProjectZIP(from: content)
        case .json:
            guard let parsed = try? JSONSerialization.jsonObject(with: Data(content.utf8), options: [.fragmentsAllowed]) else {
                throw UniversalFileExportError.invalidJSON
            }
            data = try JSONSerialization.data(withJSONObject: parsed, options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed])
        default:
            data = Data(content.utf8)
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("LiquidGPT-Generated", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(baseName).\(ext)")
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw UniversalFileExportError.fileWriteFailed
        }
    }

    private static func sanitizedBaseName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutExtension = (trimmed as NSString).deletingPathExtension
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let scalars = withoutExtension.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let clean = String(scalars).trimmingCharacters(in: CharacterSet(charactersIn: "-_. "))
        return String(clean.prefix(80))
    }

    // MARK: PDF (native iOS renderer)

    private static func makePDF(from text: String) -> Data {
        let pageSize = CGSize(width: 595.2, height: 841.8) // A4 points
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 7
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11),
            .foregroundColor: UIColor.darkText,
            .paragraphStyle: paragraph
        ]
        let attributed = NSAttributedString(string: text.isEmpty ? " " : text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let margin: CGFloat = 48
        let contentRect = CGRect(x: margin, y: margin, width: pageSize.width - margin * 2, height: pageSize.height - margin * 2)

        return renderer.pdfData { rendererContext in
            var location = 0
            repeat {
                rendererContext.beginPage()
                let context = rendererContext.cgContext
                context.saveGState()
                context.translateBy(x: 0, y: pageSize.height)
                context.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: contentRect, transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)
                CTFrameDraw(frame, context)
                let visibleRange = CTFrameGetVisibleStringRange(frame)
                context.restoreGState()
                if visibleRange.length == 0 { break }
                location += visibleRange.length
            } while location < attributed.length
        }
    }

    // MARK: RTF

    private static func makeRTF(from text: String) -> Data {
        var body = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x5C: body += "\\\\"
            case 0x7B: body += "\\{" 
            case 0x7D: body += "\\}"
            case 0x0A: body += "\\par\n"
            case 0x0D: break
            case 0x09: body += "\\tab "
            case 0x20...0x7E: body.unicodeScalars.append(scalar)
            default:
                let utf16 = Array(String(scalar).utf16)
                for unit in utf16 {
                    let signed = unit > 32767 ? Int(unit) - 65536 : Int(unit)
                    body += "\\u\(signed)?"
                }
            }
        }
        return Data("{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\f0\\fs22 \(body)}".utf8)
    }

    // MARK: DOCX (minimal Open XML package)

    private static func makeDOCX(from text: String) throws -> Data {
        let paragraphs = text.components(separatedBy: .newlines).map { line -> String in
            let clean = line.trimmingCharacters(in: .newlines)
            if clean.isEmpty { return "<w:p/>" }
            let isHeading = clean.hasPrefix("#")
            let body = isHeading ? String(clean.drop(while: { $0 == "#" || $0 == " " })) : clean
            let runProperties = isHeading ? "<w:rPr><w:b/><w:sz w:val=\"30\"/></w:rPr>" : ""
            return "<w:p><w:r>\(runProperties)<w:t xml:space=\"preserve\">\(xmlEscape(body))</w:t></w:r></w:p>"
        }.joined()

        let document = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr></w:body></w:document>
        """
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
        """
        let relationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """
        return try makeZIP([
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(relationships.utf8)),
            ("word/document.xml", Data(document.utf8))
        ])
    }

    // MARK: XLSX (CSV -> Open XML workbook)

    private static func makeXLSX(from text: String) throws -> Data {
        let rows = parseCSV(text)
        guard !rows.isEmpty else { throw UniversalFileExportError.emptySpreadsheet }
        let maxColumns = max(1, rows.map(\.count).max() ?? 1)
        var rowXML = ""
        for (rowIndex, row) in rows.enumerated() {
            var cells = ""
            for columnIndex in 0..<maxColumns {
                let value = columnIndex < row.count ? row[columnIndex] : ""
                let cellRef = "\(excelColumnName(columnIndex + 1))\(rowIndex + 1)"
                if let number = Double(value.trimmingCharacters(in: .whitespacesAndNewlines)), number.isFinite, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    cells += "<c r=\"\(cellRef)\"><v>\(number)</v></c>"
                } else {
                    cells += "<c r=\"\(cellRef)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(xmlEscape(value))</t></is></c>"
                }
            }
            rowXML += "<row r=\"\(rowIndex + 1)\">\(cells)</row>"
        }

        let sheet = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>\(rowXML)</sheetData></worksheet>
        """
        let workbook = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Dati" sheetId="1" r:id="rId1"/></sheets></workbook>
        """
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>
        """
        let rootRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """
        let workbookRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>
        """
        return try makeZIP([
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(rootRels.utf8)),
            ("xl/workbook.xml", Data(workbook.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(workbookRels.utf8)),
            ("xl/worksheets/sheet1.xml", Data(sheet.utf8))
        ])
    }

    // MARK: PPTX (text-based slide deck -> Open XML presentation)

    private static func makePPTX(from text: String) throws -> Data {
        let rawSlides = text.components(separatedBy: "--- SLIDE ---")
        let slideBlocks = rawSlides.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let slides = slideBlocks.isEmpty ? [text] : slideBlocks
        let slideIds = slides.enumerated().map { index, _ in "<p:sldId id=\"\(256 + index)\" r:id=\"rId\(index + 2)\"/>" }.joined()
        let presentationRelsSlides = slides.enumerated().map { index, _ in
            "<Relationship Id=\"rId\(index + 2)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide\" Target=\"slides/slide\(index + 1).xml\"/>"
        }.joined()
        let overrides = slides.enumerated().map { index, _ in
            "<Override PartName=\"/ppt/slides/slide\(index + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.slide+xml\"/>"
        }.joined()
        let slideXML = slides.enumerated().map { index, block in
            ("ppt/slides/slide\(index + 1).xml", Data(makeSlideXML(block).utf8))
        }
        let slideRelationships = slides.indices.map { index in
            let rels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout\" Target=\"../slideLayouts/slideLayout1.xml\"/></Relationships>"
            return ("ppt/slides/_rels/slide\(index + 1).xml.rels", Data(rels.utf8))
        }

        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/><Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/><Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>\(overrides)</Types>
        """
        let rootRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>
        """
        let presentation = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>\(slideIds)</p:sldIdLst><p:sldSz cx="12192000" cy="6858000" type="wide"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>
        """
        let presentationRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>\(presentationRelsSlides)</Relationships>
        """
        let master = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld name="Master"><p:spTree>\(emptyShapeTree)</p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="1" r:id="rId1"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle><a:lvl1pPr algn="l"><a:defRPr sz="3600" b="1"/></a:lvl1pPr></p:titleStyle><p:bodyStyle><a:lvl1pPr marL="0" indent="0"><a:defRPr sz="1800"/></a:lvl1pPr></p:bodyStyle><p:otherStyle><a:lvl1pPr><a:defRPr sz="1800"/></a:lvl1pPr></p:otherStyle></p:txStyles></p:sldMaster>
        """
        let masterRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/></Relationships>
        """
        let layout = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1"><p:cSld name="Blank"><p:spTree>\(emptyShapeTree)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>
        """
        let layoutRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>
        """
        let theme = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="LiquidGPT"><a:themeElements><a:clrScheme name="LiquidGPT"><a:dk1><a:srgbClr val="172033"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="334155"/></a:dk2><a:lt2><a:srgbClr val="F1F5F9"/></a:lt2><a:accent1><a:srgbClr val="6475E8"/></a:accent1><a:accent2><a:srgbClr val="14B8A6"/></a:accent2><a:accent3><a:srgbClr val="F59E0B"/></a:accent3><a:accent4><a:srgbClr val="EC4899"/></a:accent4><a:accent5><a:srgbClr val="8B5CF6"/></a:accent5><a:accent6><a:srgbClr val="0EA5E9"/></a:accent6><a:hlink><a:srgbClr val="2563EB"/></a:hlink><a:folHlink><a:srgbClr val="7C3AED"/></a:folHlink></a:clrScheme><a:fontScheme name="LiquidGPT"><a:majorFont><a:latin typeface="Aptos Display"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont><a:minorFont><a:latin typeface="Aptos"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme><a:fmtScheme name="LiquidGPT"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"><a:lumMod val="95000"/><a:lumOff val="5000"/></a:schemeClr></a:solidFill><a:solidFill><a:schemeClr val="phClr"><a:lumMod val="90000"/><a:lumOff val="10000"/></a:schemeClr></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="12700"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="lt1"/></a:solidFill><a:solidFill><a:schemeClr val="lt1"><a:lumMod val="95000"/></a:schemeClr></a:solidFill><a:solidFill><a:schemeClr val="lt1"><a:lumMod val="90000"/></a:schemeClr></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>
        """

        var entries: [(String, Data)] = [
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(rootRels.utf8)),
            ("ppt/presentation.xml", Data(presentation.utf8)),
            ("ppt/_rels/presentation.xml.rels", Data(presentationRels.utf8)),
            ("ppt/slideMasters/slideMaster1.xml", Data(master.utf8)),
            ("ppt/slideMasters/_rels/slideMaster1.xml.rels", Data(masterRels.utf8)),
            ("ppt/slideLayouts/slideLayout1.xml", Data(layout.utf8)),
            ("ppt/slideLayouts/_rels/slideLayout1.xml.rels", Data(layoutRels.utf8)),
            ("ppt/theme/theme1.xml", Data(theme.utf8))
        ]
        entries.append(contentsOf: slideXML)
        entries.append(contentsOf: slideRelationships)
        return try makeZIP(entries)
    }

    private static let emptyShapeTree = "<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"

    private static func makeSlideXML(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
        let nonEmpty = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let title = nonEmpty.first.map { $0.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces) } ?? "Diapositiva"
        let bodyLines = Array(nonEmpty.dropFirst())
        let titleShape = makeTextShape(id: 2, name: "Titolo", x: 650000, y: 430000, width: 10900000, height: 1250000, paragraphs: [title], isTitle: true)
        let body = bodyLines.isEmpty ? [""] : bodyLines
        let bodyShape = makeTextShape(id: 3, name: "Contenuto", x: 850000, y: 1900000, width: 10500000, height: 4300000, paragraphs: body, isTitle: false)
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree>\(emptyShapeTree)\(titleShape)\(bodyShape)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
        """
    }

    private static func makeTextShape(id: Int, name: String, x: Int, y: Int, width: Int, height: Int, paragraphs: [String], isTitle: Bool) -> String {
        let paragraphXML = paragraphs.map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let isBullet = trimmed.hasPrefix("- ") || trimmed.hasPrefix("• ")
            let value = isBullet ? String(trimmed.dropFirst(2)) : trimmed
            let pPr = isBullet ? "<a:pPr lvl=\"0\"><a:buChar char=\"•\"/></a:pPr>" : "<a:pPr/>"
            return "<a:p>\(pPr)<a:r><a:rPr lang=\"it-IT\" sz=\"\(isTitle ? 2800 : 1800)\"/><a:t xml:space=\"preserve\">\(xmlEscape(value))</a:t></a:r><a:endParaRPr lang=\"it-IT\"/></a:p>"
        }.joined()
        return "<p:sp><p:nvSpPr><p:cNvPr id=\"\(id)\" name=\"\(xmlEscape(name))\"/><p:cNvSpPr txBox=\"1\"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"\(x)\" y=\"\(y)\"/><a:ext cx=\"\(width)\" cy=\"\(height)\"/></a:xfrm><a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr wrap=\"square\" anchor=\"t\" lIns=\"50000\" rIns=\"50000\" tIns=\"50000\" bIns=\"50000\"/><a:lstStyle/>\(paragraphXML)</p:txBody></p:sp>"
    }

    // MARK: EPUB

    private static func makeEPUB(from text: String, title: String) throws -> Data {
        let paragraphs = text.components(separatedBy: .newlines).map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return "" }
            if trimmed.hasPrefix("# ") { return "<h1>\(xmlEscape(String(trimmed.dropFirst(2))))</h1>" }
            if trimmed.hasPrefix("## ") { return "<h2>\(xmlEscape(String(trimmed.dropFirst(3))))</h2>" }
            return "<p>\(xmlEscape(trimmed))</p>"
        }.joined(separator: "\n")
        let safeTitle = xmlEscape(title)
        let container = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>"
        let xhtml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><html xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>\(safeTitle)</title><meta charset=\"utf-8\"/></head><body>\(paragraphs)</body></html>"
        let nav = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\"><head><title>Indice</title></head><body><nav epub:type=\"toc\"><h1>Indice</h1><ol><li><a href=\"chapter1.xhtml\">\(safeTitle)</a></li></ol></nav></body></html>"
        let opf = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><package xmlns=\"http://www.idpf.org/2007/opf\" version=\"3.0\" unique-identifier=\"bookid\"><metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:identifier id=\"bookid\">urn:uuid:\(UUID().uuidString)</dc:identifier><dc:title>\(safeTitle)</dc:title><dc:language>it</dc:language></metadata><manifest><item id=\"chapter1\" href=\"chapter1.xhtml\" media-type=\"application/xhtml+xml\"/><item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/></manifest><spine><itemref idref=\"chapter1\"/></spine></package>"
        let entries: [(String, Data)] = [
            ("mimetype", Data("application/epub+zip".utf8)),
            ("META-INF/container.xml", Data(container.utf8)),
            ("OEBPS/content.opf", Data(opf.utf8)),
            ("OEBPS/chapter1.xhtml", Data(xhtml.utf8)),
            ("OEBPS/nav.xhtml", Data(nav.utf8))
        ]
        return try makeZIP(entries)
    }

    // MARK: ZIP project manifest

    private static func makeProjectZIP(from text: String) throws -> Data {
        let lines = text.components(separatedBy: .newlines)
        let textMarker = "=== FILE: "
        let base64Marker = "=== BASE64 FILE: "
        var entries: [(String, Data)] = []
        var currentPath: String?
        var currentEncoding = "utf-8"
        var currentContent: [String] = []

        func flushCurrent() throws {
            guard let path = currentPath else { return }
            let cleanPath = safeRelativePath(path)
            guard !cleanPath.isEmpty else { return }
            let joinedContent = currentContent.joined(separator: "\n")
            let data: Data
            if currentEncoding == "base64" {
                let compactBase64 = joinedContent.filter { !$0.isWhitespace }
                guard let decoded = Data(base64Encoded: compactBase64), !decoded.isEmpty else {
                    throw UniversalFileExportError.invalidBinaryPayload
                }
                data = decoded
            } else {
                data = Data(joinedContent.utf8)
            }
            entries.append((cleanPath, data))
        }

        for line in lines {
            if line.hasPrefix(base64Marker), line.hasSuffix(" ===") {
                try flushCurrent()
                let start = line.index(line.startIndex, offsetBy: base64Marker.count)
                let end = line.index(line.endIndex, offsetBy: -4)
                currentPath = String(line[start..<end]).trimmingCharacters(in: .whitespaces)
                currentEncoding = "base64"
                currentContent = []
            } else if line.hasPrefix(textMarker), line.hasSuffix(" ===") {
                try flushCurrent()
                let start = line.index(line.startIndex, offsetBy: textMarker.count)
                let end = line.index(line.endIndex, offsetBy: -4)
                currentPath = String(line[start..<end]).trimmingCharacters(in: .whitespaces)
                currentEncoding = "utf-8"
                currentContent = []
            } else if currentPath != nil {
                currentContent.append(line)
            }
        }
        try flushCurrent()
        guard !entries.isEmpty else { throw UniversalFileExportError.missingZipManifest }
        var seen = Set<String>()
        entries = entries.filter { seen.insert($0.0.lowercased()).inserted }
        guard !entries.isEmpty else { throw UniversalFileExportError.noValidZipFiles }
        return try makeZIP(entries)
    }

    private static func safeRelativePath(_ raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "\\", with: "/")
        let parts = normalized.split(separator: "/").filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        return parts.map { String($0).replacingOccurrences(of: ":", with: "-") }.joined(separator: "/")
    }

    // MARK: ZIP writer (ZIP32, stored entries, no external package dependency)

    private static func makeZIP(_ entries: [(String, Data)]) throws -> Data {
        struct CentralRecord {
            let name: Data
            let crc: UInt32
            let size: UInt32
            let offset: UInt32
        }
        guard entries.count <= Int(UInt16.max) else { throw UniversalFileExportError.fileWriteFailed }
        var output = Data()
        var central: [CentralRecord] = []

        for (path, data) in entries {
            let name = Data(path.utf8)
            guard data.count <= Int(UInt32.max), output.count <= Int(UInt32.max), name.count <= Int(UInt16.max) else {
                throw UniversalFileExportError.fileWriteFailed
            }
            let crc = crc32(data)
            let size = UInt32(data.count)
            let offset = UInt32(output.count)

            output.appendLE(UInt32(0x04034b50))
            output.appendLE(UInt16(20)) // version needed
            output.appendLE(UInt16(0x0800)) // UTF-8 filenames
            output.appendLE(UInt16(0)) // stored, no compression
            output.appendLE(UInt16(0)) // time
            output.appendLE(UInt16(0x0021)) // 1980-01-01
            output.appendLE(crc)
            output.appendLE(size)
            output.appendLE(size)
            output.appendLE(UInt16(name.count))
            output.appendLE(UInt16(0))
            output.append(name)
            output.append(data)
            central.append(CentralRecord(name: name, crc: crc, size: size, offset: offset))
        }

        let centralOffset = UInt32(output.count)
        for record in central {
            output.appendLE(UInt32(0x02014b50))
            output.appendLE(UInt16(20))
            output.appendLE(UInt16(20))
            output.appendLE(UInt16(0x0800))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0x0021))
            output.appendLE(record.crc)
            output.appendLE(record.size)
            output.appendLE(record.size)
            output.appendLE(UInt16(record.name.count))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt32(0))
            output.appendLE(record.offset)
            output.append(record.name)
        }
        let centralSize = UInt32(output.count) - centralOffset
        output.appendLE(UInt32(0x06054b50))
        output.appendLE(UInt16(0))
        output.appendLE(UInt16(0))
        output.appendLE(UInt16(central.count))
        output.appendLE(UInt16(central.count))
        output.appendLE(centralSize)
        output.appendLE(centralOffset)
        output.appendLE(UInt16(0))
        return output
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc = UInt32.max
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1
            }
        }
        return ~crc
    }

    // MARK: Small format helpers

    private static func xmlEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func parseCSV(_ source: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let characters = Array(source)
        var index = 0
        while index < characters.count {
            let char = characters[index]
            if char == "\"" {
                if inQuotes, index + 1 < characters.count, characters[index + 1] == "\"" {
                    field.append("\"")
                    index += 1
                } else {
                    inQuotes.toggle()
                }
            } else if char == "," && !inQuotes {
                row.append(field)
                field = ""
            } else if (char == "\n" || char == "\r") && !inQuotes {
                if char == "\r", index + 1 < characters.count, characters[index + 1] == "\n" {
                    index += 1
                }
                row.append(field)
                field = ""
                if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
                row = []
            } else {
                field.append(char)
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
        }
        return rows
    }

    private static func excelColumnName(_ number: Int) -> String {
        var value = number
        var result = ""
        while value > 0 {
            let remainder = (value - 1) % 26
            result = String(UnicodeScalar(65 + remainder)!) + result
            value = (value - 1) / 26
        }
        return result
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { rawBuffer in
            append(contentsOf: rawBuffer)
        }
    }
}
