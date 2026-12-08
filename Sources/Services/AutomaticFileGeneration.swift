import Foundation

/// Detects natural-language file requests in ordinary chat prompts and defines
/// the response contract used to turn the selected model's answer into a real
/// downloadable attachment directly in the chat flow.
struct AutomaticFileRequest: Sendable {
    let formatID: String
    let fileExtension: String
    let suggestedFileName: String

    var customExtension: String {
        formatID == GeneratedFileFormat.custom.rawValue ? fileExtension : ""
    }
}

struct AutomaticFilePayload: Sendable {
    let fileName: String
    let formatID: String
    let customExtension: String
    let contentEncoding: String
    let content: String
    let assistantText: String
}

enum AutomaticFileGeneration {
    static let startMarker = "<<<LIQUIDGPT_FILE_V1>>>"
    static let contentMarker = "<<<LIQUIDGPT_CONTENT>>>"
    static let endMarker = "<<<END_LIQUIDGPT_FILE_V1>>>"

    private static let supportedTextExtensions: Set<String> = [
        "txt", "md", "markdown", "pdf", "docx", "xlsx", "pptx", "csv", "json",
        "html", "htm", "css", "js", "mjs", "cjs", "py", "swift", "xml", "svg",
        "mmd", "rtf", "epub", "sql", "yaml", "yml", "toml", "ini", "sh", "bash",
        "zsh", "ts", "tsx", "jsx", "java", "kt", "kts", "c", "h", "cpp", "hpp",
        "cs", "go", "rs", "rb", "php", "pl", "r", "lua", "dart", "ex", "exs",
        "vue", "svelte", "scss", "less", "graphql", "proto", "dockerfile", "makefile",
        "gradle", "properties", "env", "tex", "log", "diff", "patch", "obj", "stl",
        "gltf", "m3u", "pls", "vcf", "ics", "vcard", "ical", "opml", "dxf", "gcode",
        "geojson", "dae", "ipynb", "webmanifest", "conf", "cfg", "bat", "ps1", "fish",
        "rst", "adoc", "asciidoc", "srt", "vtt", "ass", "ssa", "pem", "crt"
    ]

    /// These formats are supported when the selected model can return a valid
    /// Base64 payload. The app writes the decoded bytes with the requested extension.
    private static let binaryExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "bmp", "heic", "tif", "tiff", "ico",
        "mp3", "m4a", "wav", "aac", "flac", "ogg", "mp4", "mov", "m4v", "avi",
        "mkv", "webm", "3gp", "psd", "ai", "sketch", "fig", "blend", "fbx",
        "glb", "dmg", "ipa", "apk", "exe", "dll", "so", "7z", "rar", "zipx",
        "woff", "woff2", "ttf", "otf", "eot", "bin", "dat", "sqlite", "db",
        "doc", "docm", "xls", "xlsm", "ppt", "pptm", "odt", "ods", "odp", "pages",
        "numbers", "key", "tar", "gz", "bz2", "xz", "cab", "iso", "class", "jar",
        "avif", "jxl", "raw", "dng", "cr2", "nef", "arw", "orf", "rw2", "aiff", "aif",
        "mid", "midi", "opus", "amr", "ape", "mpeg", "mpg", "m2v", "mts", "mxf",
        "3ds", "3mf", "usdz", "pdb"
    ]

    private static func usesBinaryPayload(for fileExtension: String) -> Bool {
        let ext = fileExtension.lowercased()
        if ext == "zip" { return false } // ZIP is assembled from a text/base64 manifest.
        if binaryExtensions.contains(ext) { return true }
        // Unknown/custom extensions are treated as binary by default so the app never
        // writes UTF-8 prose under an arbitrary binary extension.
        return !supportedTextExtensions.contains(ext)
    }

    /// Detects ordinary chat requests for a deliverable. This deliberately accepts
    /// natural phrasing such as "mi fai un PDF", "voglio una tabella Excel" or
    /// "turn this into a Word document"; the user never needs to open a generator UI.
    static func detectRequest(in rawPrompt: String) -> AutomaticFileRequest? {
        let prompt = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return nil }
        let lower = prompt.lowercased()
        let normalized = lower.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)

        let explicitVerbs = [
            "crea", "creare", "creami", "crei", "genera", "generare", "generami", "generi",
            "prepara", "preparare", "preparami", "prepari", "produci", "produrre", "esporta",
            "esportare", "allega", "allegare", "salva", "salvare", "salvami", "salva come",
            "scarica", "scaricare", "scaricami", "download", "stampa", "stampami", "fammi", "fai", "costruisci",
            "realizza", "realizzami", "realizzare", "sviluppa", "sviluppami", "sviluppare",
            "implementa", "implementami", "implementare", "progetta", "progettami", "progettare",
            "costruiscimi", "componi", "componimi", "redigi", "redigimi", "scrivi", "scrivimi",
            "scrivere", "vorrei", "voglio", "mi serve", "mi occorre", "dammi", "fornisci",
            "trasforma", "trasformalo", "trasformala", "converti", "convertire", "convertimelo",
            "convertimela", "metti in", "impagina", "impaginami", "disegna", "disegnami",
            "genera", "crea un", "crea una", "mi puoi fare", "puoi creare",
            "puoi farmi", "puoi prepararmi", "mi fai", "mi crei", "mi generi", "mi prepari",
            "create", "generate", "make", "prepare", "export", "attach", "save as", "write",
            "build", "produce", "give me", "provide", "download", "save", "save this as", "print", "turn this into", "convert this",
            "develop", "develop me", "design", "design me", "code", "code me", "set up",
            "put together", "i need", "i want", "i would like", "would like", "could you",
            "can you make", "can i get", "please make", "please create", "please provide"
        ]
        let hasCreationIntent = explicitVerbs.contains { verb in
            normalized.range(of: "\\b" + NSRegularExpression.escapedPattern(for: verb) + "\\b", options: .regularExpression) != nil
        }

        let explicitFileTerms = [
            "file", "files", "documento", "documenti", "document", "documents", "pdf", "word", "docx",
            "excel", "xlsx", "foglio di calcolo", "spreadsheet", "csv", "presentazione", "powerpoint",
            "pptx", "slide", "archivio", "zip", "ebook", "e-book", "script", "codice", "sorgente",
            "source code", "progetto", "repository", "pagina html", "sito web", "applicazione", "app ios",
            "mermaid", "curriculum", " cv ", "report", "relazione", "lettera", "svg", "vettoriale",
            "immagine", "foto", "logo", "icona", "grafica", "grafico", "chart", "diagramma",
            "audio", "musica", "suono", "video", "filmato", "animazione", "modello 3d",
            "modello tridimensionale", "font", "database", "backup", "tabella", "elenco",
            "app", "ios app", "android app", "web app", "website", "webpage", "pagina web", "sito", "software",
            "project", "source file", "progetto", "programma", "program", "python", "swift",
            "javascript", "typescript", "kotlin", "rust", "java", "golang", "bash", "sql", "code"
        ]
        let hasCVTerm = normalized.range(of: #"\bcv\b"#, options: .regularExpression) != nil
        let hasFileTerm = explicitFileTerms.contains { normalized.contains($0) } || hasCVTerm
        let extensionMatch = firstRequestedExtension(in: normalized)

        let howToPatterns = [
            #"^\s*(come posso|come si|come faccio|how do i|how to|what is|cosa significa|spiegami come)\b"#,
            #"\b(spiegami|illustrami|insegnami|explain|teach me)\b.{0,50}\b(creare|crea|genera|make|create)\b"#
        ]
        let looksLikeHowToQuestion = howToPatterns.contains {
            normalized.range(of: $0, options: .regularExpression) != nil
        }
        let explicitlyDeclinesFile = [
            "non creare un file", "non generare un file", "senza creare file", "non voglio un file",
            "non allegare un file", "no file", "don't create a file", "do not generate a file",
            "without creating a file", "just explain", "solo spiegami", "solo testo", "no attachment"
        ].contains { normalized.contains($0) }

        // A deliverable can be requested implicitly ("un PDF della relazione", "in formato
        // Excel") even when the sentence has no explicit creation verb.
        let implicitNounRequestPatterns = [
            #"^\s*(un|una|the|a|an)\s+(file|pdf|documento|document|foglio|tabella|presentazione|archivio|zip|ebook|immagine|foto|logo|video|audio|spreadsheet)\b"#,
            #"^\s*(il mio|la mia|my|the)\s+(cv|curriculum|resume|résumé)\b"#
        ]
        let hasImplicitNounRequest = implicitNounRequestPatterns.contains {
            normalized.range(of: $0, options: .regularExpression) != nil
        }
        let hasImplicitFormatPhrase = [
            #"\b(in|come|nel formato|in formato|in un file)\s+(pdf|word|docx|excel|xlsx|csv|pptx|powerpoint|zip|html|json|svg|png|jpg|mp3|mp4)\b"#,
            #"\b(downloadable|scaricabile|da scaricare|allegato|attachment)\b"#
        ].contains { normalized.range(of: $0, options: .regularExpression) != nil }

        guard (hasCreationIntent && (hasFileTerm || extensionMatch != nil || hasImplicitFormatPhrase))
                || (hasImplicitNounRequest && (hasFileTerm || extensionMatch != nil)),
              !looksLikeHowToQuestion,
              !explicitlyDeclinesFile else { return nil }

        let selected = chooseFormat(prompt: prompt, lower: normalized, explicitExtension: extensionMatch)
        let name = suggestedBaseName(from: prompt, fallback: selected.extension == "zip" ? "progetto" : "file-generato")
        return AutomaticFileRequest(
            formatID: selected.formatID,
            fileExtension: selected.extension,
            suggestedFileName: "\(name).\(selected.extension)"
        )
    }

    static func recommendedMaxTokens(for request: AutomaticFileRequest) -> Int {
        // The normal chat default is 2,048 tokens, which is often too small for a
        // complete document or a multi-file project. Raise the budget automatically.
        if request.fileExtension.lowercased() == "zip" || usesBinaryPayload(for: request.fileExtension) {
            return 16_384
        }
        return 8_192
    }

    static func systemInstruction(for request: AutomaticFileRequest) -> String {
        let binary = usesBinaryPayload(for: request.fileExtension)
        let encoding = binary ? "base64" : "utf-8"
        let contentRule = binary
            ? "Restituisci SOLO il Base64 dei byte del file richiesto, senza prefissi data:, spazi, spiegazioni o blocchi Markdown. La risposta deve essere un Base64 valido e decodificabile."
            : "Restituisci il contenuto testuale completo e valido per il formato richiesto."
        return """

        MODALITÀ CREAZIONE FILE AUTOMATICA IN CHAT — OBBLIGATORIA:
        L'ultimo messaggio dell'utente richiede un file. Crea il file adesso nella stessa risposta, senza chiedere all'utente di premere pulsanti, aprire menu o usare un generatore separato.
        Il formato richiesto è .\(request.fileExtension) (identificatore interno: \(request.formatID)). Nome suggerito: \(request.suggestedFileName).
        Scrivi prima una breve frase naturale nella lingua dell'utente. Subito dopo, emetti ESATTAMENTE un blocco macchina con questa struttura, senza blocchi Markdown attorno ai marcatori:

        \(startMarker)
        filename: nome-file.\(request.fileExtension)
        format: \(request.formatID)
        custom-extension: \(request.customExtension.isEmpty ? "(vuoto)" : request.customExtension)
        content-encoding: \(encoding)
        \(contentMarker)
        CONTENUTO COMPLETO DEL FILE
        \(endMarker)

        REGOLE IMPORTANTI:
        - Non omettere il blocco: l'app lo trasforma in un allegato reale e scaricabile direttamente nella risposta della chat.
        - \(contentRule)
        - Non inventare contenuti binari: se il modello non è tecnicamente in grado di produrre byte validi, non dichiarare di aver generato il file.
        - Per ZIP, dentro il contenuto crea un manifesto multi-file: per ogni file testuale usa `=== FILE: percorso/nome.ext ===` e poi il contenuto integrale. Per eventuali file binari usa `=== BASE64 FILE: percorso/nome.ext ===` seguito dal Base64 puro dei byte. Includi README e tutti i file necessari. Non usare percorsi assoluti o segmenti `..`.
        - Per XLSX, restituisci CSV valido con intestazioni; l'app lo convertirà in un vero workbook XLSX.
        - Per PPTX, separa le diapositive con `--- SLIDE ---`; la prima riga di ogni diapositiva è il titolo e le successive sono i punti.
        - Per DOCX, PDF, EPUB e RTF, restituisci testo ben strutturato con titoli e paragrafi.
        - Per JSON, restituisci JSON valido. Per HTML, SVG, codice e altri formati testuali, restituisci il sorgente completo e valido.
        - Per i formati binari indicati da content-encoding: base64, il contenuto deve essere Base64 puro dei byte del file, non il testo descrittivo del file.
        - Il nome deve essere un semplice nome file con estensione corretta, non un percorso.
        - Non ripetere i marcatori di protocollo all'interno del contenuto. Non dichiarare di aver creato il file se non hai prodotto il blocco completo.
        """
    }

    /// While streaming, show only the conversational part and never leak the
    /// machine payload into the visible chat bubble.
    static func visibleAssistantText(from rawResponse: String) -> String {
        guard let start = rawResponse.range(of: startMarker) else { return rawResponse }
        return String(rawResponse[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parsePayload(from rawResponse: String) -> AutomaticFilePayload? {
        guard let start = rawResponse.range(of: startMarker),
              let end = rawResponse.range(of: endMarker, range: start.upperBound..<rawResponse.endIndex) else {
            return nil
        }

        let block = String(rawResponse[start.upperBound..<end.lowerBound])
        guard let contentRange = block.range(of: contentMarker) else { return nil }

        let header = String(block[..<contentRange.lowerBound])
        let rawContent = String(block[contentRange.upperBound...])
        let content = rawContent.trimmingCharacters(in: .newlines)
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        var fields: [String: String] = [:]
        for line in header.components(separatedBy: .newlines) {
            guard let separator = line.firstIndex(of: ":") else { continue }
            let key = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespacesAndNewlines)
            fields[key] = value
        }

        let formatID = (fields["format"] ?? "").lowercased()
        guard !formatID.isEmpty else { return nil }

        let rawFileName = fields["filename"] ?? "file-generato.txt"
        let extensionFromName = (rawFileName as NSString).pathExtension.lowercased()
        let customExtension = (fields["custom-extension"] ?? "").lowercased()
        let contentEncoding = (fields["content-encoding"] ?? "utf-8").lowercased()
        guard contentEncoding == "utf-8" || contentEncoding == "base64" else { return nil }
        let fileName = sanitizeSuggestedFileName(rawFileName)
        let assistantText = String(rawResponse[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)

        return AutomaticFilePayload(
            fileName: fileName.isEmpty ? "file-generato.\(extensionFromName.isEmpty ? "txt" : extensionFromName)" : fileName,
            formatID: formatID,
            customExtension: customExtension == "(vuoto)" ? "" : customExtension,
            contentEncoding: contentEncoding,
            content: content,
            assistantText: assistantText
        )
    }

    private static func firstRequestedExtension(in prompt: String) -> String? {
        let patterns = [
            // Explicit extension token: "as .dxf", "file .png".
            #"(?:^|[^a-z0-9])\.([a-z0-9]{1,12})(?:\b|$)"#,
            // Filename with suffix: "crea il report-final.xlsx".
            #"\b[a-z0-9_-]+\.([a-z0-9]{2,12})\b"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: prompt, range: NSRange(prompt.startIndex..., in: prompt)),
                  let range = Range(match.range(at: 1), in: prompt) else { continue }
            let candidate = String(prompt[range]).lowercased()
            if supportedTextExtensions.contains(candidate) || binaryExtensions.contains(candidate) {
                return candidate
            }
            // Accept custom extensions when they are written as a standalone suffix.
            // Avoid mistaking common web domains (.com/.it/.org/...) for file types.
            let commonDomains: Set<String> = ["com", "org", "net", "it", "io", "ai", "co", "uk", "us", "dev", "app", "edu", "gov"]
            if !commonDomains.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func chooseFormat(
        prompt: String,
        lower: String,
        explicitExtension: String?
    ) -> (formatID: String, extension: String) {
        if let ext = explicitExtension {
            let known: [String: String] = [
                "htm": "html", "mjs": "javascript", "cjs": "javascript", "markdown": "markdown",
                "py": "python", "js": "javascript", "md": "markdown", "mmd": "mermaid"
            ]
            if let alias = known[ext] { return (alias, ext) }
            if let knownFormat = GeneratedFileFormat(rawValue: ext) { return (knownFormat.rawValue, knownFormat.fileExtension) }
            return (GeneratedFileFormat.custom.rawValue, ext)
        }

        let assetOnlyRequest = ["logo", "icona", "grafica", "immagine", "foto"].contains { lower.contains($0) }
        let projectPackageRequest =
            lower.contains("zip") ||
            lower.contains("repository") ||
            lower.contains("software") ||
            lower.contains("applicazione") ||
            lower.contains("app ios") ||
            lower.contains("ios app") ||
            lower.contains("android app") ||
            lower.contains("web app") ||
            lower.contains("website") ||
            lower.range(of: #"\bapp\b"#, options: .regularExpression) != nil ||
            lower.contains("più file") ||
            lower.contains("piu file") ||
            lower.contains("cartelle") ||
            ((lower.contains("project") || lower.contains("progetto")) && !assetOnlyRequest)
        if projectPackageRequest {
            return (GeneratedFileFormat.zip.rawValue, "zip")
        }
        if lower.contains("powerpoint") || lower.contains("presentazione") || lower.contains("slide") {
            return (GeneratedFileFormat.pptx.rawValue, "pptx")
        }

        let codeArtifactIntent = ["script", "program", "programma", "codice", "code", "funzione", "function", "tool", "app"].contains { lower.contains($0) }
        if codeArtifactIntent {
            if lower.contains("python") { return (GeneratedFileFormat.python.rawValue, "py") }
            if lower.contains("swift") { return (GeneratedFileFormat.swift.rawValue, "swift") }
            if lower.contains("typescript") { return (GeneratedFileFormat.custom.rawValue, "ts") }
            if lower.contains("javascript") { return (GeneratedFileFormat.javascript.rawValue, "js") }
            if lower.contains("kotlin") { return (GeneratedFileFormat.custom.rawValue, "kt") }
            if lower.contains("rust") { return (GeneratedFileFormat.custom.rawValue, "rs") }
            if lower.contains("golang") || lower.contains("go language") { return (GeneratedFileFormat.custom.rawValue, "go") }
            if lower.contains("java") { return (GeneratedFileFormat.custom.rawValue, "java") }
            if lower.contains("bash") { return (GeneratedFileFormat.custom.rawValue, "sh") }
            if lower.contains("c++") { return (GeneratedFileFormat.custom.rawValue, "cpp") }
            if lower.contains("c#") { return (GeneratedFileFormat.custom.rawValue, "cs") }
            if lower.contains("ruby") { return (GeneratedFileFormat.custom.rawValue, "rb") }
            if lower.contains("php") { return (GeneratedFileFormat.custom.rawValue, "php") }
            if lower.contains("sql") { return (GeneratedFileFormat.custom.rawValue, "sql") }
        }

        if lower.contains("excel") || lower.contains("foglio di calcolo") || lower.contains("spreadsheet") {
            return (GeneratedFileFormat.xlsx.rawValue, "xlsx")
        }
        if lower.contains("pdf") || lower.contains("da stampare") {
            return (GeneratedFileFormat.pdf.rawValue, "pdf")
        }
        if lower.contains("word") || lower.contains("docx") || lower.contains("curriculum") || lower.contains("cv ") || lower.contains("relazione") || lower.contains("report") || lower.contains("documento") || lower.contains("lettera") {
            return (GeneratedFileFormat.docx.rawValue, "docx")
        }
        if lower.contains("ebook") || lower.contains("e-book") {
            return (GeneratedFileFormat.epub.rawValue, "epub")
        }
        if lower.contains("website") || lower.contains("sito web") {
            return (GeneratedFileFormat.zip.rawValue, "zip")
        }
        if lower.contains("html") || lower.contains("pagina web") || lower.contains("webpage") {
            return (GeneratedFileFormat.html.rawValue, "html")
        }
        if lower.contains("json") {
            return (GeneratedFileFormat.json.rawValue, "json")
        }
        if lower.contains("csv") {
            return (GeneratedFileFormat.csv.rawValue, "csv")
        }
        if lower.contains("python") {
            return (GeneratedFileFormat.python.rawValue, "py")
        }
        if lower.contains("swift") {
            return (GeneratedFileFormat.swift.rawValue, "swift")
        }
        if lower.contains("typescript") {
            return (GeneratedFileFormat.custom.rawValue, "ts")
        }
        if lower.contains("javascript") || lower.contains("script") {
            return (GeneratedFileFormat.javascript.rawValue, "js")
        }
        if lower.contains("kotlin") {
            return (GeneratedFileFormat.custom.rawValue, "kt")
        }
        if lower.contains("rust") {
            return (GeneratedFileFormat.custom.rawValue, "rs")
        }
        if lower.contains("golang") || lower.contains("go language") {
            return (GeneratedFileFormat.custom.rawValue, "go")
        }
        if lower.contains("java") {
            return (GeneratedFileFormat.custom.rawValue, "java")
        }
        if lower.contains("bash") {
            return (GeneratedFileFormat.custom.rawValue, "sh")
        }
        if lower.contains("c++") {
            return (GeneratedFileFormat.custom.rawValue, "cpp")
        }
        if lower.contains("c#") {
            return (GeneratedFileFormat.custom.rawValue, "cs")
        }
        if lower.contains("ruby") {
            return (GeneratedFileFormat.custom.rawValue, "rb")
        }
        if lower.contains("php") {
            return (GeneratedFileFormat.custom.rawValue, "php")
        }
        if lower.contains("sql") {
            return (GeneratedFileFormat.custom.rawValue, "sql")
        }
        if lower.contains("svg") || lower.contains("vettoriale") || lower.contains("logo vettoriale") || lower.contains("logo") || lower.contains("icona") || lower.contains("grafica") {
            return (GeneratedFileFormat.svg.rawValue, "svg")
        }
        if lower.contains("immagine") || lower.contains("foto") || lower.contains("picture") || lower.contains("image") {
            return (GeneratedFileFormat.custom.rawValue, "png")
        }
        if lower.contains("audio") || lower.contains("musica") || lower.contains("suono") || lower.contains("sound") || lower.contains("music") {
            return (GeneratedFileFormat.custom.rawValue, "mp3")
        }
        if lower.contains("video") || lower.contains("filmato") || lower.contains("animazione") {
            return (GeneratedFileFormat.custom.rawValue, "mp4")
        }
        if lower.contains("modello 3d") || lower.contains("modello tridimensionale") {
            return (GeneratedFileFormat.custom.rawValue, "obj")
        }
        if lower.contains("diagramma") || lower.contains("mermaid") {
            return (GeneratedFileFormat.mermaid.rawValue, "mmd")
        }
        if lower.contains("grafico") || lower.contains("chart") {
            return (GeneratedFileFormat.svg.rawValue, "svg")
        }
        if lower.contains("tabella") || lower.contains("elenco") {
            return (GeneratedFileFormat.csv.rawValue, "csv")
        }
        if lower.contains("codice") || lower.contains("sorgente") || lower.contains("programma") {
            return (GeneratedFileFormat.python.rawValue, "py")
        }
        if lower.contains("file") && (lower.contains("tabella") || lower.contains("elenco")) {
            return (GeneratedFileFormat.csv.rawValue, "csv")
        }
        return (GeneratedFileFormat.txt.rawValue, "txt")
    }

    private static func suggestedBaseName(from prompt: String, fallback: String) -> String {
        let lower = prompt.lowercased()
        if let range = lower.range(of: #"(?:chiamato|chiamata|denominato|denominata|nome\s+file)\s+[\"']?([a-z0-9_-]+)"#, options: .regularExpression) {
            let match = String(lower[range])
            let words = match.split(whereSeparator: { $0.isWhitespace })
            if let last = words.last {
                let cleaned = String(last).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !cleaned.isEmpty { return cleaned }
            }
        }
        return fallback
    }

    private static func sanitizeSuggestedFileName(_ raw: String) -> String {
        let component = URL(fileURLWithPath: raw).lastPathComponent
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_. "))
        let cleanScalars = component.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let cleaned = String(cleanScalars).trimmingCharacters(in: CharacterSet(charactersIn: " .-_"))
        return String(cleaned.prefix(120))
    }
}
