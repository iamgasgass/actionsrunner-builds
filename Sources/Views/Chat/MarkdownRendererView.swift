import SwiftUI

enum MarkdownBlock: Identifiable {
    case paragraph(id: Int, text: String)
    case heading(id: Int, level: Int, text: String)
    case codeBlock(id: Int, language: String, code: String)
    case blockquote(id: Int, text: String)
    case bulletList(id: Int, items: [String])
    case numberedList(id: Int, items: [(String, String)])
    case table(id: Int, headers: [String], rows: [[String]])
    case divider(id: Int)

    var id: Int {
        switch self {
        case .paragraph(let id, _),
             .heading(let id, _, _),
             .codeBlock(let id, _, _),
             .blockquote(let id, _),
             .bulletList(let id, _),
             .numberedList(let id, _),
             .table(let id, _, _),
             .divider(let id):
            return id
        }
    }
}

struct MarkdownRendererView: View {
    let markdown: String
    var onOpenCanvas: ((String, String) -> Void)? = nil

    var body: some View {
        let blocks = Self.parse(markdown)
        VStack(alignment: .leading, spacing: 11) {
            ForEach(blocks) { block in
                switch block {
                case .paragraph(_, let text):
                    inlineMarkdownText(text)
                        .font(.body)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)

                case .heading(_, let level, let text):
                    inlineMarkdownText(text)
                        .font(headingFont(level))
                        .fontWeight(.bold)
                        .padding(.top, level == 1 ? 6 : 3)
                        .fixedSize(horizontal: false, vertical: true)

                case .codeBlock(_, let language, let code):
                    CodeBlockCardView(
                        language: language,
                        code: code,
                        onOpenCanvas: {
                            onOpenCanvas?(language, code)
                        }
                    )

                case .blockquote(_, let text):
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.75))
                            .frame(width: 3.5)
                        inlineMarkdownText(text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)

                case .bulletList(_, let items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 8) {
                                Text("•")
                                    .font(.body.bold())
                                    .foregroundStyle(.secondary)
                                inlineMarkdownText(item)
                                    .font(.body)
                                    .lineSpacing(3.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                case .numberedList(_, let items):
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, pair in
                            HStack(alignment: .top, spacing: 8) {
                                Text(pair.0)
                                    .font(.body.monospacedDigit().weight(.medium))
                                    .foregroundStyle(.secondary)
                                inlineMarkdownText(pair.1)
                                    .font(.body)
                                    .lineSpacing(3.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                case .table(_, let headers, let rows):
                    MarkdownTableView(headers: headers, rows: rows)

                case .divider:
                    Divider()
                        .padding(.vertical, 4)
                }
            }
        }
        .textSelection(.enabled)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .title2
        case 2: return .title3
        default: return .headline
        }
    }

    private func inlineMarkdownText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return Text(attributed)
        }
        return Text(source)
    }

    // MARK: - Block Parser

    static func parse(_ input: String) -> [MarkdownBlock] {
        let lines = input.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var nextId = 0
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // Fenced code block
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    let current = lines[i]
                    if current.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        i += 1
                        break
                    }
                    codeLines.append(current)
                    i += 1
                }
                blocks.append(.codeBlock(id: nextId, language: lang.isEmpty ? "code" : lang, code: codeLines.joined(separator: "\n")))
                nextId += 1
                continue
            }

            // Horizontal divider
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.divider(id: nextId))
                nextId += 1
                i += 1
                continue
            }

            // Headings
            if trimmed.hasPrefix("### ") {
                blocks.append(.heading(id: nextId, level: 3, text: String(trimmed.dropFirst(4))))
                nextId += 1
                i += 1
                continue
            }
            if trimmed.hasPrefix("## ") {
                blocks.append(.heading(id: nextId, level: 2, text: String(trimmed.dropFirst(3))))
                nextId += 1
                i += 1
                continue
            }
            if trimmed.hasPrefix("# ") {
                blocks.append(.heading(id: nextId, level: 1, text: String(trimmed.dropFirst(2))))
                nextId += 1
                i += 1
                continue
            }

            // Blockquote
            if trimmed.hasPrefix("> ") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix("> ") {
                        quoteLines.append(String(t.dropFirst(2)))
                        i += 1
                    } else if t == ">" {
                        quoteLines.append("")
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.blockquote(id: nextId, text: quoteLines.joined(separator: "\n")))
                nextId += 1
                continue
            }

            // Markdown Table
            if trimmed.hasPrefix("|") && i + 1 < lines.count && lines[i + 1].trimmingCharacters(in: .whitespaces).contains("---") {
                let headers = parseTableRow(trimmed)
                i += 2 // skip header + separator
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.hasPrefix("|") {
                        rows.append(parseTableRow(rowTrimmed))
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.table(id: nextId, headers: headers, rows: rows))
                nextId += 1
                continue
            }

            // Bullet list
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                var items: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix("- ") || t.hasPrefix("* ") {
                        items.append(String(t.dropFirst(2)))
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.bulletList(id: nextId, items: items))
                nextId += 1
                continue
            }

            // Numbered list
            if Self.numberedPrefix(trimmed) != nil {
                var items: [(String, String)] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if let m = Self.numberedPrefix(t) {
                        items.append(m)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.numberedList(id: nextId, items: items))
                nextId += 1
                continue
            }

            // Standard paragraph
            var paraLines: [String] = []
            while i < lines.count {
                let raw = lines[i]
                let t = raw.trimmingCharacters(in: .whitespaces)
                if t.isEmpty || t.hasPrefix("```") || t.hasPrefix("#") || t.hasPrefix("> ") || t.hasPrefix("- ") || t.hasPrefix("* ") || t == "---" || Self.numberedPrefix(t) != nil {
                    break
                }
                paraLines.append(raw)
                i += 1
            }
            if !paraLines.isEmpty {
                blocks.append(.paragraph(id: nextId, text: paraLines.joined(separator: "\n")))
                nextId += 1
            }
        }

        return blocks
    }

    private static func parseTableRow(_ row: String) -> [String] {
        var trimmed = row.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func numberedPrefix(_ line: String) -> (String, String)? {
        guard let dotIdx = line.firstIndex(of: ".") else { return nil }
        let numPart = line[..<dotIdx]
        guard !numPart.isEmpty, numPart.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line.index(after: dotIdx)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        let content = String(line[line.index(after: afterDot)...])
        return ("\(numPart).", content)
    }
}

// MARK: - Code Block & Claude Artifact Liquid Glass Card

struct CodeBlockCardView: View {
    let language: String
    let code: String
    var onOpenCanvas: (() -> Void)? = nil

    @State private var copied = false
    @Environment(\.colorScheme) private var colorScheme

    private var previewKind: ArtifactPreviewKind {
        ArtifactPreviewKind.detect(language: language, code: code)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Interactive Claude Artifact Banner for Live Previewable code (HTML, React, SVG, Mermaid)
            if previewKind.supportsLivePreview, let onOpenCanvas {
                Button {
                    HapticManager.shared.impact(.medium)
                    onOpenCanvas()
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor.opacity(0.18))
                                .frame(width: 34, height: 34)
                            Image(systemName: "play.fill")
                                .font(.caption.bold())
                                .foregroundStyle(Color.accentColor)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(previewKind.badgeTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("Tocca per aprire l'Anteprima Live & Modifica Artifact")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(colorScheme == .dark ? 0.12 : 0.08))
                }
                .buttonStyle(.plain)

                Divider().opacity(0.35)
            }

            HStack {
                Text(language.lowercased())
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if let onOpenCanvas {
                    Button {
                        HapticManager.shared.impact(.light)
                        onOpenCanvas()
                    } label: {
                        Label(previewKind.supportsLivePreview ? "Anteprima" : "Artifact", systemImage: previewKind.supportsLivePreview ? "eye" : "rectangle.and.pencil.and.ellipsis")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 10)
                }

                Button {
                    UIPasteboard.general.string = code
                    HapticManager.shared.impact(.light)
                    withAnimation(.spring(response: 0.3)) {
                        copied = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        withAnimation { copied = false }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Copiato" : "Copia")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(copied ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05))

            Divider().opacity(0.35)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(colorScheme == .dark ? Color(red: 0.90, green: 0.93, blue: 0.98) : Color(red: 0.12, green: 0.14, blue: 0.18))
                    .padding(14)
                    .textSelection(.enabled)
            }
        }
        .background(colorScheme == .dark ? Color(red: 0.08, green: 0.09, blue: 0.11) : Color(red: 0.94, green: 0.95, blue: 0.97))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        }
    }
}

// MARK: - Table View

struct MarkdownTableView: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        Text(header)
                            .font(.caption.bold())
                            .frame(minWidth: 110, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                    }
                }
                .background(Color.primary.opacity(0.07))

                Divider()

                ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                    HStack(spacing: 0) {
                        ForEach(0..<headers.count, id: \.self) { cIdx in
                            let val = cIdx < row.count ? row[cIdx] : ""
                            Text(val)
                                .font(.caption)
                                .frame(minWidth: 110, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                        }
                    }
                    if rIdx < rows.count - 1 {
                        Divider().opacity(0.4)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
            }
        }
    }
}

// MARK: - Canvas Artifact Sheet

struct CanvasArtifactSheet: View {
    let language: String
    @State var code: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Label(language.uppercased(), systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.caption.monospaced().bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlassCapsule(interactive: false)

                    Spacer()

                    Text("\(code.components(separatedBy: "\n").count) righe")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.vertical, 10)

                TextEditor(text: $code)
                    .font(.system(.callout, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 12)
            }
            .background(AuroraGlassBackdrop(style: 0))
            .navigationTitle("Canvas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = code
                        HapticManager.shared.impact(.light)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { copied = false }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }

                    ShareLink(item: code) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
    }
}
