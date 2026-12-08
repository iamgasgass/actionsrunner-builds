import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import PDFKit

struct ComposerBarView: View {
    @Binding var inputText: String
    @Binding var attachments: [PendingAttachment]
    let isStreaming: Bool
    let settings: AppSettings
    let onSend: () -> Void
    let onStop: () -> Void
    let onOpenVoiceMode: () -> Void

    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var importError: String?
    @FocusState private var isFocused: Bool

    private let speech = SpeechService.shared

    var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    var body: some View {
        VStack(spacing: 8) {
            // Claude Coding Studio Quick Actions Bar (when Coding Mode is ON)
            if settings.codingStudioMode {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        codingActionPill(title: "Web App / UI", icon: "play.rectangle.fill") {
                            inputText = "Crea una web app interattiva completa in un unico blocco ```html con CSS moderno e JS per: "
                            isFocused = true
                        }
                        codingActionPill(title: "SwiftUI", icon: "swift") {
                            inputText = "Scrivi codice SwiftUI completo e compilabile (zero placeholder) per: "
                            isFocused = true
                        }
                        codingActionPill(title: "Debug & Fix", icon: "ladybug.fill") {
                            inputText = "Trova la causa del bug, spiega il problema e fornisci il codice corretto completo:\n\n"
                            isFocused = true
                        }
                        codingActionPill(title: "Architettura", icon: "point.3.connected.trianglepath.dotted") {
                            inputText = "Progetta l'architettura con diagramma ```mermaid e struttura modulare per: "
                            isFocused = true
                        }
                        codingActionPill(title: "Code Review", icon: "checkmark.shield.fill") {
                            inputText = "Esegui una code review approfondita su sicurezza, performance e edge-case:\n\n"
                            isFocused = true
                        }
                        codingActionPill(title: "Unit Test", icon: "testtube.2") {
                            inputText = "Scrivi una suite completa di unit test coprendo casi normali ed edge-case per:\n\n"
                            isFocused = true
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            // Attachment & Active Mode Chips
            if !attachments.isEmpty || settings.codingStudioMode || settings.deepReasoningMode || settings.webContextMode {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if settings.codingStudioMode {
                            modeChip(title: "Coding Studio", icon: "chevron.left.forwardslash.chevron.right", tint: .indigo) {
                                settings.codingStudioMode = false
                            }
                        }
                        if settings.deepReasoningMode {
                            modeChip(title: "Ragionamento", icon: "brain.head.profile", tint: .purple) {
                                settings.deepReasoningMode = false
                            }
                        }
                        if settings.webContextMode {
                            modeChip(title: "Analisi Estesa", icon: "globe", tint: .blue) {
                                settings.webContextMode = false
                            }
                        }

                        ForEach(attachments) { item in
                            attachmentThumbnail(item)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            // Main Floating Liquid Glass Bar
            LiquidGlassGroup(spacing: 10) {
                HStack(alignment: .bottom, spacing: 8) {
                    // "+" Attachment & Tools Menu Button
                    Menu {
                        Button {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                showCamera = true
                            }
                        } label: {
                            Label("Scatta foto", systemImage: "camera")
                        }

                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label("Libreria foto", systemImage: "photo.on.rectangle")
                        }

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Allega file, PDF o ZIP", systemImage: "doc.badge.plus")
                        }

                        Divider()

                        Toggle(isOn: Bindable(settings).codingStudioMode) {
                            Label("Coding Studio & Artifacts", systemImage: "chevron.left.forwardslash.chevron.right")
                        }

                        Toggle(isOn: Bindable(settings).deepReasoningMode) {
                            Label("Ragionamento Profondo", systemImage: "brain.head.profile")
                        }

                        Toggle(isOn: Bindable(settings).webContextMode) {
                            Label("Analisi Approfondita", systemImage: "globe")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 38, height: 38)
                            .liquidGlassCircle(interactive: true)
                    }

                    // Input Capsule
                    HStack(alignment: .bottom, spacing: 6) {
                        if speech.isRecording {
                            liveDictationOverlay
                        } else {
                            TextField(settings.codingStudioMode ? "Descrivi codice, app o bug da risolvere..." : "Chiedi qualcosa...", text: $inputText, axis: .vertical)
                                .lineLimit(1...6)
                                .focused($isFocused)
                                .textFieldStyle(.plain)
                                .font(.body)
                                .padding(.vertical, 8)
                                .padding(.leading, 14)
                        }

                        // Dictation Mic Button
                        Button {
                            HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                            if speech.isRecording {
                                let captured = speech.transcribedText
                                speech.stopRecording()
                                if !captured.isEmpty {
                                    inputText = inputText.isEmpty ? captured : "\(inputText) \(captured)"
                                }
                            } else {
                                speech.startRecording()
                            }
                        } label: {
                            Image(systemName: speech.isRecording ? "checkmark.circle.fill" : "mic")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(speech.isRecording ? Color.accentColor : .secondary)
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 4)
                        .padding(.bottom, 2)
                    }
                    .liquidGlass(cornerRadius: 22, interactive: true)

                    // Send / Stop / Voice Mode Button
                    if isStreaming {
                        Button {
                            HapticManager.shared.impact(.medium, enabled: settings.hapticsEnabled)
                            onStop()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.primary, in: Circle())
                        }
                        .buttonStyle(.plain)
                    } else if canSend {
                        Button {
                            HapticManager.shared.impact(.medium, enabled: settings.hapticsEnabled)
                            isFocused = false
                            onSend()
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.accentColor, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    } else {
                        Button {
                            HapticManager.shared.impact(.medium, enabled: settings.hapticsEnabled)
                            isFocused = false
                            onOpenVoiceMode()
                        } label: {
                            Image(systemName: "waveform")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 38, height: 38)
                                .liquidGlassCircle(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItems, maxSelectionCount: 4, matching: .images)
        .onChange(of: selectedPhotoItems) { _, newItems in
            Task {
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let compressed = await Task.detached(priority: .userInitiated) {
                            guard let uiImage = UIImage(data: data) else { return nil as Data? }
                            return Self.compressImageForVision(uiImage)
                        }.value
                        if let compressed {
                            attachments.append(
                                PendingAttachment(
                                    kind: .image,
                                    fileName: "Foto.jpg",
                                    imageData: compressed,
                                    extractedText: nil
                                )
                            )
                        }
                    }
                }
                selectedPhotoItems.removeAll()
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraCaptureView { image in
                if let compressed = Self.compressImageForVision(image) {
                    attachments.append(
                        PendingAttachment(
                            kind: .image,
                            fileName: "Scatto.jpg",
                            imageData: compressed,
                            extractedText: nil
                        )
                    )
                }
            }
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.zip, .plainText, .pdf, .json, .sourceCode, .commaSeparatedText, .data],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task {
                    for url in urls {
                        let attachment = await Task.detached(priority: .userInitiated) {
                            Self.extractDocumentAttachment(from: url)
                        }.value
                        if let attachment {
                            attachments.append(attachment)
                        } else {
                            await MainActor.run {
                                importError = "Il file non è supportato, è vuoto oppure supera il limite di 100 MB. Per gli archivi ZIP viene conservato il file originale nella chat."
                            }
                        }
                    }
                }
            }
        }
        .alert("File non allegato", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "Impossibile leggere il file selezionato.")
        }
    }

    private var liveDictationOverlay: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.accentColor)
                        .frame(
                            width: 3,
                            height: max(6, min(22, 8 + speech.audioLevel * CGFloat((idx % 3 + 1) * 8)))
                        )
                        .animation(.easeOut(duration: 0.12), value: speech.audioLevel)
                }
            }

            Text(speech.transcribedText.isEmpty ? "In ascolto..." : speech.transcribedText)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(2)

            Spacer()
        }
        .padding(.vertical, 9)
        .padding(.leading, 14)
    }

    private func codingActionPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.bold())
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .liquidGlassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func modeChip(title: String, icon: String, tint: Color, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2)
            Text(title)
                .font(.caption.weight(.medium))
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .liquidGlassCapsule(interactive: true, tint: tint)
    }

    private func attachmentThumbnail(_ item: PendingAttachment) -> some View {
        ZStack(alignment: .topTrailing) {
            if item.kind == .image, let data = item.imageData, let uiImg = UIImage(data: data) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: item.kind == .archive ? "archivebox.fill" : "doc.text.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(item.fileName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .liquidGlass(cornerRadius: 14)
            }

            Button {
                attachments.removeAll { $0.id == item.id }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white, Color.black.opacity(0.7))
            }
            .buttonStyle(.plain)
            .offset(x: 4, y: -4)
        }
    }

    private nonisolated static func compressImageForVision(_ image: UIImage) -> Data? {
        let maxDimension: CGFloat = 1280
        let size = image.size
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.78)
    }

    private nonisolated static func extractDocumentAttachment(from url: URL) -> PendingAttachment? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let fileName = url.lastPathComponent
        if url.pathExtension.lowercased() == "zip" {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let fileSize = attributes[.size] as? NSNumber,
                  fileSize.int64Value <= 100 * 1024 * 1024,
                  let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                  !data.isEmpty else {
                return nil
            }
            return PendingAttachment(
                kind: .archive,
                fileName: fileName,
                imageData: nil,
                extractedText: nil,
                fileData: data
            )
        }

        if url.pathExtension.lowercased() == "pdf", let pdf = PDFDocument(url: url) {
            var fullText = ""
            for pageIndex in 0..<min(pdf.pageCount, 30) {
                if let pageText = pdf.page(at: pageIndex)?.string {
                    fullText += pageText + "\n"
                }
            }
            let trimmed = String(fullText.prefix(24000))
            return PendingAttachment(kind: .document, fileName: fileName, imageData: nil, extractedText: trimmed)
        }

        if let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) {
            return PendingAttachment(kind: .document, fileName: fileName, imageData: nil, extractedText: String(text.prefix(24000)))
        }
        return nil
    }
}

// MARK: - UIKit Camera Picker

struct CameraCaptureView: UIViewControllerRepresentable {
    var onImageCaptured: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraCaptureView
        init(_ parent: CameraCaptureView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImageCaptured(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
