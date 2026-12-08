import SwiftUI

struct ChatFileAttachmentCard: View {
    let attachment: ChatFileAttachment

    private var fileURL: URL? {
        ChatFileStore.url(for: attachment)
    }

    private var fileIcon: String {
        switch (attachment.fileName as NSString).pathExtension.lowercased() {
        case "zip": return "archivebox.fill"
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx", "rtf", "txt", "md": return "doc.text.fill"
        case "xls", "xlsx", "csv": return "tablecells"
        case "ppt", "pptx": return "rectangle.on.rectangle"
        case "png", "jpg", "jpeg", "gif", "heic", "svg": return "photo"
        case "mp3", "m4a", "wav", "aac": return "waveform"
        case "mp4", "mov", "m4v": return "video.fill"
        default: return "doc.fill"
        }
    }

    private var fileTypeLabel: String {
        let ext = (attachment.fileName as NSString).pathExtension.uppercased()
        return ext.isEmpty ? "FILE" : ext
    }

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: fileIcon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 42, height: 46)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(fileTypeLabel)
                    if let size = ChatFileStore.fileSizeDescription(for: attachment) {
                        Text("·")
                        Text(size)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 3)

            if let fileURL {
                ShareLink(item: fileURL) {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 15, weight: .bold))
                        Text("Salva")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .frame(minWidth: 48, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Salva o condividi \(attachment.fileName)")
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("File non trovato nello spazio di archiviazione dell'app")
            }
        }
        .padding(11)
        .frame(maxWidth: 340)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        }
    }
}
