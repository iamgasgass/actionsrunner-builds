import Foundation
import UniformTypeIdentifiers

/// Stores chat attachments inside the app's Documents directory so their URLs
/// remain valid after the generator sheet is dismissed and across app launches.
enum ChatFileStore {
    enum StoreError: LocalizedError {
        case invalidFileName
        case invalidAttachmentPath
        case missingSourceFile
        case couldNotCreateDirectory
        case couldNotSaveFile

        var errorDescription: String? {
            switch self {
            case .invalidFileName:
                return "Il nome del file non è valido."
            case .invalidAttachmentPath:
                return "Il percorso dell'allegato non è valido."
            case .missingSourceFile:
                return "Il file da allegare non esiste più."
            case .couldNotCreateDirectory:
                return "Non è possibile creare la cartella degli allegati."
            case .couldNotSaveFile:
                return "Non è stato possibile salvare il file nella conversazione."
            }
        }
    }

    private static let folderName = "LiquidGPTChatFiles"

    static func persist(sourceURL: URL) throws -> ChatFileAttachment {
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw StoreError.missingSourceFile
        }

        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let fileName = sanitizedFileName(sourceURL.lastPathComponent)
        guard !fileName.isEmpty else { throw StoreError.invalidFileName }

        let destination = try makeDestination(fileName: fileName)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destination.url)
        } catch {
            try? FileManager.default.removeItem(at: destination.folder)
            throw StoreError.couldNotSaveFile
        }

        return ChatFileAttachment(
            fileName: fileName,
            relativePath: destination.relativePath,
            mimeType: mimeType(for: fileName)
        )
    }

    static func persist(data: Data, fileName rawFileName: String) throws -> ChatFileAttachment {
        let fileName = sanitizedFileName(rawFileName)
        guard !fileName.isEmpty, !data.isEmpty else { throw StoreError.invalidFileName }

        let destination = try makeDestination(fileName: fileName)
        do {
            try data.write(to: destination.url, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: destination.folder)
            throw StoreError.couldNotSaveFile
        }

        return ChatFileAttachment(
            fileName: fileName,
            relativePath: destination.relativePath,
            mimeType: mimeType(for: fileName)
        )
    }

    static func url(for attachment: ChatFileAttachment) -> URL? {
        let parts = attachment.relativePath.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count == 2,
              !parts.contains("."),
              !parts.contains(".."),
              let folderID = UUID(uuidString: String(parts[0])) else {
            return nil
        }

        let name = String(parts[1])
        guard sanitizedFileName(name) == name else { return nil }

        let root = attachmentsDirectory()
            .appendingPathComponent(folderID.uuidString, isDirectory: true)
        let url = root.appendingPathComponent(name, isDirectory: false)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func fileSizeDescription(for attachment: ChatFileAttachment) -> String? {
        guard let url = url(for: attachment),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return nil
        }
        return ByteCountFormatter.string(fromByteCount: size.int64Value, countStyle: .file)
    }

    static func remove(_ attachment: ChatFileAttachment) {
        guard let url = url(for: attachment) else { return }
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.removeItem(at: folder)
    }

    private static func makeDestination(fileName: String) throws -> (folder: URL, url: URL, relativePath: String) {
        let folderID = UUID()
        let folder = attachmentsDirectory().appendingPathComponent(folderID.uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw StoreError.couldNotCreateDirectory
        }
        let url = folder.appendingPathComponent(fileName, isDirectory: false)
        return (folder, url, "\(folderID.uuidString)/\(fileName)")
    }

    private static func attachmentsDirectory() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(folderName, isDirectory: true)
    }

    private static func sanitizedFileName(_ rawName: String) -> String {
        let lastComponent = URL(fileURLWithPath: rawName).lastPathComponent
        let ext = (lastComponent as NSString).pathExtension
        let base = (lastComponent as NSString).deletingPathExtension
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ ."))

        func clean(_ value: String) -> String {
            let scalars = value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
            return String(scalars).trimmingCharacters(in: CharacterSet(charactersIn: " .-_"))
        }

        let cleanBase = String(clean(base).prefix(100))
        let cleanExtension = String(clean(ext).replacingOccurrences(of: " ", with: "").prefix(16))
        guard !cleanBase.isEmpty else { return "" }
        return cleanExtension.isEmpty ? cleanBase : "\(cleanBase).\(cleanExtension)"
    }

    private static func mimeType(for fileName: String) -> String {
        let ext = (fileName as NSString).pathExtension
        return UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
    }
}
