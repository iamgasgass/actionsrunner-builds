import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

public struct ContentView: View {
    @State private var store = AppStore()
    @State private var dictation = SpeechDictationService()
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var isFileImporterPresented: Bool = false
    @State private var copiedToast: Bool = false

    public init() {}

    public var body: some View {
        ZStack(alignment: .leading) {
            LiquidMeshBackground()

            VStack(spacing: 0) {
                topLiquidHeader
                chatMessagesScroll
                bottomComposerBar
            }

            if store.isSidebarOpen {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            store.isSidebarOpen = false
                        }
                    }

                sidebarDrawer
                    .transition(.move(edge: .leading))
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $store.isModelPickerPresented) {
            ModelPickerSheet(store: store)
        }
        .sheet(isPresented: $store.isSettingsPresented) {
            SettingsView(store: store)
        }
        .fullScreenCover(isPresented: $store.isVoiceModePresented) {
            VoiceModeView(store: store)
        }
        .sheet(item: $store.activeStudioArtifact) { artifact in
            CodingStudioView(artifact: artifact) { iteratedPrompt in
                store.sendCurrentPrompt(overrideText: iteratedPrompt)
            }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.plainText, .sourceCode, .json, .html, .xml, .data],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
        .onChange(of: selectedPhotoItems) { _, newItems in
            Task { await handleSelectedPhotos(newItems) }
        }
        .task {
            await store.refreshLiveCatalog()
        }
    }

    private var topLiquidHeader: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    store.isSidebarOpen.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .liquidGlassSurface(cornerRadius: 19, tintOpacity: 0.12)
            }
            .buttonStyle(.plain)

            Button {
                store.isModelPickerPresented = true
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.selectedModel.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text("\(store.config.routingStrategy.rawValue) • \(store.availableModels.count) modelli")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.62))
                    }

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.cyan)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .liquidGlassSurface(cornerRadius: 20, tintOpacity: 0.12)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                store.createNewConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.body.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .liquidGlassSurface(cornerRadius: 19, tintOpacity: 0.12)
            }
            .buttonStyle(.plain)

            Button {
                store.isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .liquidGlassSurface(cornerRadius: 19, tintOpacity: 0.12)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var statusDotColor: Color {
        guard let reachable = store.serverReachable else { return .yellow }
        return reachable ? .green : .orange
    }

    private var chatMessagesScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if store.activeConversation.messages.isEmpty {
                        welcomeHeroCard
                            .padding(.top, 36)
                    } else {
                        ForEach(store.activeConversation.messages) { msg in
                            MessageBubbleView(
                                message: msg,
                                onOpenArtifact: { artifact in
                                    store.activeStudioArtifact = artifact
                                },
                                onCopyText: { text in
                                    UIPasteboard.general.string = text
                                    copiedToast = true
                                }
                            )
                            .id(msg.id)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .onChange(of: store.activeConversation.messages.last?.content) { _, _ in
                if let lastID = store.activeConversation.messages.last?.id {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
    }

    private var welcomeHeroCard: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Color.cyan.opacity(0.2))
                    .frame(width: 74, height: 74)
                Image(systemName: "drop.halffull")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(.cyan)
            }

            VStack(spacing: 6) {
                Text("LiquidGPT v12")
                    .font(.title2.bold())
                    .foregroundStyle(.white)

                Text("Smart Routing su \(store.availableModels.count) modelli FreeLLMAPI • Coding Studio • Voice Mode")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                quickStarterChip(
                    title: "Coding Studio App",
                    subtitle: "Genera dashboard HTML5 interattiva",
                    icon: "sparkles.rectangle.stack",
                    prompt: "Crea una web app HTML5/CSS/JS completa in un singolo file con tema Liquid Glass per monitorare un timer Pomodoro interattivo con grafici."
                )
                quickStarterChip(
                    title: "Deep Reasoning",
                    subtitle: "Analisi architetturale Swift 6",
                    icon: "brain.head.profile",
                    prompt: "Spiega le best practice di isolamento @MainActor e Sendable in Swift 6 con esempi pratici."
                )
                quickStarterChip(
                    title: "Genera SVG Vettoriale",
                    subtitle: "Logo geometrico con live preview",
                    icon: "scribble.variable",
                    prompt: "Genera un logo vettoriale SVG moderno e minimalista con sfumature ciano e blu profondo."
                )
                quickStarterChip(
                    title: "Revisione Codice",
                    subtitle: "Ottimizzazione performance",
                    icon: "bolt.shield.fill",
                    prompt: "Analizza come ridurre le allocazioni di memoria durante lo streaming SSE ad alta frequenza su iOS."
                )
            }
        }
        .padding(20)
        .liquidGlassSurface(cornerRadius: 26, tintOpacity: 0.10)
    }

    private func quickStarterChip(title: String, subtitle: String, icon: String, prompt: String) -> some View {
        Button {
            store.sendCurrentPrompt(overrideText: prompt)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(.cyan)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .liquidGlassSurface(cornerRadius: 16, tintOpacity: 0.08)
        }
        .buttonStyle(.plain)
    }

    private var bottomComposerBar: some View {
        VStack(spacing: 8) {
            if !store.pendingAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.pendingAttachments) { item in
                            HStack(spacing: 6) {
                                Image(systemName: item.kind == .image ? "photo" : "doc.text")
                                    .foregroundStyle(.cyan)
                                Text(item.filename)
                                    .font(.caption)
                                    .lineLimit(1)
                                Button {
                                    store.pendingAttachments.removeAll { $0.id == item.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .liquidGlassSurface(cornerRadius: 14, tintOpacity: 0.14)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    PhotosPicker(selection: $selectedPhotoItems, maxSelectionCount: 4, matching: .images) {
                        Label("Libreria Foto", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        isFileImporterPresented = true
                    } label: {
                        Label("Allega File di Codice / Testo", systemImage: "doc.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }

                TextField("Chiedi a LiquidGPT...", text: $store.draftPrompt, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.vertical, 6)

                Button {
                    if dictation.isRecording {
                        dictation.stopDictation()
                    } else {
                        Task {
                            await dictation.startDictation { liveText in
                                store.draftPrompt = liveText
                            }
                        }
                    }
                } label: {
                    Image(systemName: dictation.isRecording ? "stop.circle.fill" : "mic.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(dictation.isRecording ? .red : .white.opacity(0.85))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)

                if store.isGenerating {
                    Button {
                        store.cancelGeneration()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.orange))
                    }
                } else if !store.draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.pendingAttachments.isEmpty {
                    Button {
                        dictation.stopDictation()
                        store.sendCurrentPrompt()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.cyan))
                    }
                } else {
                    Button {
                        dictation.stopDictation()
                        store.isVoiceModePresented = true
                    } label: {
                        Image(systemName: "waveform")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.black)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.cyan))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlassSurface(cornerRadius: 26, tintOpacity: 0.14)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var sidebarDrawer: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Conversazioni")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    store.createNewConversation()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.cyan)
                }
            }
            .padding(.top, 16)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(store.conversations) { conv in
                        HStack {
                            Button {
                                store.selectConversation(conv.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(conv.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("\(conv.messages.count) messaggi")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.deleteConversation(conv.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(conv.id == store.activeConversationID ? Color.cyan.opacity(0.18) : Color.white.opacity(0.05))
                        )
                    }
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                Text("Server: \(store.config.serverBaseURL)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Text("LiquidGPT iOS v12.0")
                    .font(.caption2)
                    .foregroundStyle(.cyan.opacity(0.85))
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 16)
        .frame(width: 285)
        .frame(maxHeight: .infinity)
        .liquidGlassSurface(cornerRadius: 0, tintOpacity: 0.14)
        .ignoresSafeArea(edges: .vertical)
    }

    private func handleSelectedPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let rawData = try? await item.loadTransferable(type: Data.self) {
                let compressed = Self.compressImageData(rawData) ?? rawData
                let attachment = ChatAttachment(
                    kind: .image,
                    filename: "foto_\(Int.random(in: 1000...9999)).jpg",
                    mimeType: "image/jpeg",
                    data: compressed
                )
                store.pendingAttachments.append(attachment)
            }
        }
        selectedPhotoItems = []
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            guard url.startAccessingSecurityScopedResource() else { continue }
            defer { url.stopAccessingSecurityScopedResource() }
            if let data = try? Data(contentsOf: url) {
                let attachment = ChatAttachment(
                    kind: .document,
                    filename: url.lastPathComponent,
                    mimeType: "text/plain",
                    data: data
                )
                store.pendingAttachments.append(attachment)
            }
        }
    }

    private nonisolated static func compressImageData(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let maxDim: CGFloat = 1280
        let scale = min(1.0, maxDim / max(image.size.width, image.size.height))
        let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.78)
    }
}
