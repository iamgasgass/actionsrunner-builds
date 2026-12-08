import SwiftUI
import SwiftData

struct CanvasPayload: Identifiable {
    let id = UUID()
    let language: String
    let code: String
}

struct RootContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ChatThread.updatedAt, order: .reverse) private var threads: [ChatThread]

    let settings: AppSettings

    @State private var selectedThread: ChatThread? = nil
    @State private var isTemporaryChat = false
    @State private var temporaryMessages: [ChatMessage] = []

    @State private var inputText = ""
    @State private var pendingAttachments: [PendingAttachment] = []
    @State private var isStreaming = false
    @State private var streamingMessageId: UUID? = nil
    @State private var generationTask: Task<Void, Never>? = nil

    // Only endpoint-confirmed models are shown. The bundled 436-entry catalogue
    // is metadata for matching IDs, not a list of executable backends.
    @State private var availableModels: [AIModelInfo] = []
    @State private var isServerReachable = false
    @State private var hasCompletedModelSync = false

    // Scroll & Drawer State
    @State private var isUserScrolledUp = false
    @State private var lastAutoScrollTime: TimeInterval = 0
    @State private var isDrawerOpen = false
    @State private var dragOffset: CGFloat = 0
    @State private var showModelPicker = false
    @State private var showSettings = false
    @State private var showVoiceMode = false
    @State private var activeCanvas: CanvasPayload? = nil
    @State private var fileOperationError: String?

    private var activeMessages: [ChatMessage] {
        if isTemporaryChat {
            return temporaryMessages
        }
        return selectedThread?.sortedMessages ?? []
    }

    private var activeModelDisplayName: String {
        if !hasCompletedModelSync { return "Sincronizzo modelli…" }
        if let found = availableModels.first(where: { $0.id.lowercased() == settings.selectedModelId.lowercased() }) {
            return found.name
        }
        return isServerReachable ? settings.selectedModelId : "Endpoint non raggiungibile"
    }

    private var modelAvailabilityLabel: String {
        if !hasCompletedModelSync { return "Sincronizzazione modelli…" }
        let isClassic = FreeLLMService.isClassicEndpoint(settings.baseURL)
        if isClassic {
            return availableModels.isEmpty ? "Nessun modello Classic rilevato" : "\(availableModels.count) modello disponibile · Classic"
        }
        return availableModels.isEmpty ? "Nessun modello rilevato" : "\(availableModels.count) modelli disponibili"
    }

    var body: some View {
        GeometryReader { geo in
            let drawerWidth = min(315, geo.size.width * 0.82)

            ZStack(alignment: .leading) {
                // Main Chat Stage
                mainChatStage
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(x: isDrawerOpen ? drawerWidth + dragOffset : max(0, dragOffset))
                    .overlay {
                        if isDrawerOpen {
                            Color.black.opacity(0.28)
                                .ignoresSafeArea()
                                .offset(x: drawerWidth + dragOffset)
                                .onTapGesture {
                                    closeDrawer()
                                }
                        }
                    }

                // Side History Drawer
                ChatHistoryDrawerView(
                    threads: threads,
                    selectedThread: $selectedThread,
                    isTemporaryChat: $isTemporaryChat,
                    isServerReachable: isServerReachable,
                    settings: settings,
                    onNewChat: startNewChat,
                    onDeleteThread: deleteThread,
                    onOpenSettings: {
                        closeDrawer()
                        showSettings = true
                    },
                    onCloseDrawer: closeDrawer
                )
                .frame(width: drawerWidth)
                .offset(x: isDrawerOpen ? min(0, dragOffset) : -drawerWidth + max(0, dragOffset))
            }
            .gesture(
                DragGesture(minimumDistance: 22)
                    .onChanged { value in
                        if !isDrawerOpen && value.startLocation.x < 42 && value.translation.width > 0 {
                            dragOffset = min(drawerWidth, value.translation.width)
                        } else if isDrawerOpen && value.translation.width < 0 {
                            dragOffset = max(-drawerWidth, value.translation.width)
                        }
                    }
                    .onEnded { value in
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            if !isDrawerOpen {
                                if dragOffset > drawerWidth * 0.35 {
                                    isDrawerOpen = true
                                    HapticManager.shared.impact(.soft, enabled: settings.hapticsEnabled)
                                }
                            } else {
                                if dragOffset < -drawerWidth * 0.3 {
                                    isDrawerOpen = false
                                }
                            }
                            dragOffset = 0
                        }
                    }
            )
        }
        .task {
            _ = await refreshModelsFromServer()
        }
        .sheet(isPresented: $showModelPicker) {
            ModelPickerSheetView(
                selectedModelId: Bindable(settings).selectedModelId,
                models: $availableModels,
                settings: settings,
                onRefreshModels: {
                    _ = await refreshModelsFromServer()
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                settings: settings,
                threads: threads,
                isServerReachable: $isServerReachable,
                onRefreshModels: refreshModelsFromServer,
                onClearAllHistory: clearAllHistory
            )
        }
        .fullScreenCover(isPresented: $showVoiceMode) {
            VoiceModeView(settings: settings) { userQuery, aiReply in
                appendVoiceTurn(userQuery: userQuery, aiReply: aiReply)
            }
        }
        .sheet(item: $activeCanvas) { payload in
            ArtifactStudioSheet(
                language: payload.language,
                code: payload.code,
                settings: settings
            )
        }
        .alert("Impossibile allegare il file", isPresented: Binding(
            get: { fileOperationError != nil },
            set: { if !$0 { fileOperationError = nil } }
        )) {
            Button("OK", role: .cancel) { fileOperationError = nil }
        } message: {
            Text(fileOperationError ?? "Si è verificato un errore durante il salvataggio del file.")
        }
    }

    // MARK: - Main Chat Canvas

    private var mainChatStage: some View {
        ZStack {
            AuroraGlassBackdrop(style: settings.glassBackdropStyle)

            VStack(spacing: 0) {
                // Floating Liquid Glass Top Navigation Header
                topFloatingHeader

                // Temporary Chat Banner
                if isTemporaryChat {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.slash.fill")
                            .font(.caption)
                        Text("Chat temporanea: non verrà salvata nella cronologia")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .liquidGlassCapsule(interactive: false)
                    .padding(.top, 4)
                }

                // Message Stream or Empty State
                if activeMessages.isEmpty {
                    emptyChatStateView
                } else {
                    messagesScrollView
                }

                // Bottom Floating Liquid Glass Composer
                ComposerBarView(
                    inputText: $inputText,
                    attachments: $pendingAttachments,
                    isStreaming: isStreaming,
                    settings: settings,
                    onSend: sendMessage,
                    onStop: stopGeneration,
                    onOpenVoiceMode: {
                        showVoiceMode = true
                    }
                )
            }
        }
    }

    // MARK: - Top Floating Liquid Glass Header

    private var topFloatingHeader: some View {
        LiquidGlassGroup(spacing: 10) {
            HStack {
                // Left Sidebar Drawer Button
                Button {
                    HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        isDrawerOpen.toggle()
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .liquidGlassCircle(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()

                // Center Model Selector Pill
                Button {
                    HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                    showModelPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Text(activeModelDisplayName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()

                // Right Controls: Temporary Chat & New Chat
                HStack(spacing: 8) {
                    if activeMessages.isEmpty {
                        Button {
                            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                            withAnimation(.spring(response: 0.3)) {
                                isTemporaryChat.toggle()
                                if isTemporaryChat {
                                    selectedThread = nil
                                    temporaryMessages.removeAll()
                                }
                            }
                        } label: {
                            Image(systemName: isTemporaryChat ? "bubble.left.fill" : "bubble.left")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(isTemporaryChat ? Color.accentColor : .primary)
                                .frame(width: 38, height: 38)
                                .liquidGlassCircle(interactive: true, tint: isTemporaryChat ? .accentColor : nil)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                            startNewChat()
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 38, height: 38)
                                .liquidGlassCircle(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    // MARK: - Empty Chat State (ChatGPT iOS Style)

    private var emptyChatStateView: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .frame(width: 68, height: 68)
                        .liquidGlassCircle(interactive: true)
                    ChatGPTKnotLogo(size: 36, isSpinning: false)
                }

                Text("Come posso aiutarti oggi?")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                HStack(spacing: 8) {
                    Button {
                        showModelPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 7, height: 7)
                            Text(modelAvailabilityLabel)
                                .font(.caption.weight(.medium))
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                        withAnimation(.spring(response: 0.3)) {
                            settings.codingStudioMode.toggle()
                            if settings.codingStudioMode && settings.selectedModelId == "gemini-3.8-flash" {
                                settings.selectedModelId = "north-mini-code-1-0"
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.caption2.bold())
                            Text(settings.codingStudioMode ? "Coding ON" : "Coding Mode")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(settings.codingStudioMode ? Color.indigo : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassCapsule(interactive: true, tint: settings.codingStudioMode ? .indigo : nil)
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Horizontal Prompt Suggestions
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(settings.codingStudioMode ? PromptSuggestion.codingDefaults : PromptSuggestion.defaults) { item in
                        Button {
                            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                            inputText = item.prompt
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: item.icon)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(item.tint)
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(item.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 195, alignment: .leading)
                            .padding(14)
                            .liquidGlass(cornerRadius: 18, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: - Messages Feed (Throttled Auto-Scroll + Scroll-to-Bottom Pill)

    private var messagesScrollView: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(spacing: 22) {
                        ForEach(activeMessages) { msg in
                            MessageBubbleView(
                                message: msg,
                                isStreaming: isStreaming && streamingMessageId == msg.id,
                                availableModels: availableModels,
                                settings: settings,
                                onRegenerate: { overrideModel in
                                    regenerateResponse(for: msg, overrideModelId: overrideModel)
                                },
                                onEditUserMessage: { updatedText in
                                    editAndResend(message: msg, newText: updatedText)
                                },
                                onSaveContext: {
                                    try? modelContext.save()
                                },
                                onOpenCanvas: { lang, code in
                                    activeCanvas = CanvasPayload(language: lang, code: code)
                                }
                            )
                            .id(msg.id)
                        }

                        Color.clear
                            .frame(height: 16)
                            .id("BOTTOM_ANCHOR")
                            .onAppear { isUserScrolledUp = false }
                            .onDisappear { isUserScrolledUp = true }
                    }
                    .padding(.top, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: activeMessages.last?.content) { _, _ in
                    if isStreaming && !isUserScrolledUp {
                        let now = Date.timeIntervalSinceReferenceDate
                        if now - lastAutoScrollTime >= 0.12 {
                            lastAutoScrollTime = now
                            proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: activeMessages.count) { _, _ in
                    isUserScrolledUp = false
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                    }
                }

                if isUserScrolledUp && activeMessages.count > 1 {
                    Button {
                        HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                        isUserScrolledUp = false
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                        }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .liquidGlassCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 10)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
    }

    // MARK: - Chat Actions & 30Hz Coalesced Streaming Orchestration

    private func startNewChat() {
        stopGeneration()
        removeFileAttachments(in: temporaryMessages)
        selectedThread = nil
        temporaryMessages.removeAll()
        inputText = ""
        pendingAttachments.removeAll()
        isUserScrolledUp = false
    }

    private func closeDrawer() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isDrawerOpen = false
            dragOffset = 0
        }
    }

    private func removeFileAttachments(in messages: [ChatMessage]) {
        for message in messages {
            for attachment in message.fileAttachments {
                ChatFileStore.remove(attachment)
            }
        }
    }

    private func deleteThread(_ thread: ChatThread) {
        removeFileAttachments(in: thread.messages)
        if selectedThread?.id == thread.id {
            selectedThread = nil
        }
        modelContext.delete(thread)
        try? modelContext.save()
    }

    private func clearAllHistory() {
        stopGeneration()
        removeFileAttachments(in: temporaryMessages)
        selectedThread = nil
        for thread in threads {
            removeFileAttachments(in: thread.messages)
            modelContext.delete(thread)
        }
        try? modelContext.save()
    }

    private func sendMessage() {
        guard hasCompletedModelSync else {
            fileOperationError = "Sto ancora sincronizzando i modelli dell'endpoint selezionato. Riprova tra qualche istante: in questo modo LiquidGPT non invierà il prompt a un modello rimasto memorizzato da un provider precedente."
            return
        }
        let rawPrompt = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawPrompt.isEmpty || !pendingAttachments.isEmpty else { return }
        guard availableModels.contains(where: { $0.id.caseInsensitiveCompare(settings.selectedModelId) == .orderedSame }) else {
            fileOperationError = "Il modello selezionato non è stato confermato dall'endpoint attivo. Apri il selettore modelli e sincronizza il provider: LiquidGPT non invierà la richiesta a un modello rimasto memorizzato da un altro servizio."
            return
        }

        var fullPromptText = rawPrompt
        var docNames: [String] = []
        var imageB64s: [String] = []
        var chatFiles: [ChatFileAttachment] = []

        for attachment in pendingAttachments {
            switch attachment.kind {
            case .image:
                if let base64 = attachment.base64JPEG {
                    imageB64s.append(base64)
                }
            case .document:
                docNames.append(attachment.fileName)
                if let extracted = attachment.extractedText, !extracted.isEmpty {
                    fullPromptText += "\n\n--- Contenuto file allegato: \(attachment.fileName) ---\n\(extracted)"
                }
            case .archive:
                guard let data = attachment.fileData else {
                    fileOperationError = "I dati dell'archivio \(attachment.fileName) non sono più disponibili. Seleziona di nuovo il file."
                    return
                }
                do {
                    let stored = try ChatFileStore.persist(data: data, fileName: attachment.fileName)
                    chatFiles.append(stored)
                    fullPromptText += "\n\nArchivio ZIP allegato alla conversazione: \(stored.fileName). Il file originale è conservato come allegato scaricabile. Il contenuto interno dell'archivio non viene automaticamente passato al modello AI da questo endpoint."
                } catch {
                    fileOperationError = error.localizedDescription
                    return
                }
            }
        }

        inputText = ""
        pendingAttachments.removeAll()
        isUserScrolledUp = false

        let targetThread: ChatThread?
        if isTemporaryChat {
            targetThread = nil
        } else if let existing = selectedThread {
            targetThread = existing
        } else {
            let newThread = ChatThread(
                title: String(rawPrompt.prefix(36)).isEmpty ? "Nuova chat" : String(rawPrompt.prefix(36)),
                modelId: settings.selectedModelId
            )
            modelContext.insert(newThread)
            selectedThread = newThread
            targetThread = newThread
        }

        let userMsg = ChatMessage(
            role: .user,
            content: fullPromptText,
            modelId: settings.selectedModelId,
            attachmentNames: docNames,
            imageBase64List: imageB64s,
            fileAttachments: chatFiles,
            thread: targetThread
        )

        if let targetThread {
            targetThread.messages.append(userMsg)
            targetThread.updatedAt = Date()
        } else {
            temporaryMessages.append(userMsg)
        }

        triggerAssistantReply(in: targetThread, modelOverride: nil)
    }

    private func regenerateResponse(for assistantMessage: ChatMessage, overrideModelId: String?) {
        stopGeneration()
        if let overrideModelId {
            settings.selectedModelId = overrideModelId
        }

        if isTemporaryChat {
            if let idx = temporaryMessages.firstIndex(where: { $0.id == assistantMessage.id }) {
                temporaryMessages.removeSubrange(idx...)
            }
            triggerAssistantReply(in: nil, modelOverride: overrideModelId)
        } else if let thread = selectedThread {
            let sorted = thread.sortedMessages
            if let idx = sorted.firstIndex(where: { $0.id == assistantMessage.id }) {
                let toDelete = sorted[idx...]
                for m in toDelete {
                    thread.messages.removeAll { $0.id == m.id }
                    modelContext.delete(m)
                }
            }
            triggerAssistantReply(in: thread, modelOverride: overrideModelId)
        }
    }

    private func editAndResend(message: ChatMessage, newText: String) {
        stopGeneration()
        message.content = newText

        if isTemporaryChat {
            if let idx = temporaryMessages.firstIndex(where: { $0.id == message.id }), idx + 1 < temporaryMessages.count {
                temporaryMessages.removeSubrange((idx + 1)...)
            }
            triggerAssistantReply(in: nil, modelOverride: nil)
        } else if let thread = selectedThread {
            let sorted = thread.sortedMessages
            if let idx = sorted.firstIndex(where: { $0.id == message.id }), idx + 1 < sorted.count {
                for m in sorted[(idx + 1)...] {
                    thread.messages.removeAll { $0.id == m.id }
                    modelContext.delete(m)
                }
            }
            triggerAssistantReply(in: thread, modelOverride: nil)
        }
    }

    private func triggerAssistantReply(in thread: ChatThread?, modelOverride: String?) {
        let modelToUse = modelOverride ?? settings.selectedModelId

        let assistantMsg = ChatMessage(
            role: .assistant,
            content: "",
            modelId: modelToUse,
            thread: thread
        )

        if let thread {
            thread.messages.append(assistantMsg)
            thread.updatedAt = Date()
            thread.modelId = modelToUse
        } else {
            temporaryMessages.append(assistantMsg)
        }

        isStreaming = true
        streamingMessageId = assistantMsg.id

        let historySource = thread?.sortedMessages ?? temporaryMessages
        let latestUserPrompt = historySource.last(where: { $0.role == .user })?.content ?? ""
        let automaticFileRequest = AutomaticFileGeneration.detectRequest(in: latestUserPrompt)
        let isClassicZeroKey = FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey)
        let classicModelRoutingNotice: String = {
            guard isClassicZeroKey, modelToUse.lowercased() != "openai-fast" else { return "" }
            return "Nota sul modello: hai selezionato `\(modelToUse)`, ma Classic API Zero-Key inoltra le richieste a `openai-fast`; non sta eseguendo il provider indicato nel catalogo. Per usare davvero un modello FREE specifico, configura il gateway FreeLLMAPI raggiungibile dall'iPhone (IP LAN del computer, non localhost) e la sua chiave unificata, oppure il relativo endpoint/provider con la sua chiave.\n\n"
        }()
        var systemPrompt = settings.composeSystemPrompt()
        if let automaticFileRequest {
            systemPrompt += "\n\n" + AutomaticFileGeneration.systemInstruction(for: automaticFileRequest)
        }
        var requestMessages: [LLMRequestMessage] = [
            LLMRequestMessage(role: "system", text: systemPrompt, imageBase64List: [])
        ]

        for msg in historySource where msg.id != assistantMsg.id {
            requestMessages.append(
                LLMRequestMessage(
                    role: msg.roleRaw,
                    text: msg.content,
                    imageBase64List: msg.imageBase64List
                )
            )
        }

        let startTime = Date()
        let isFirstTurn = historySource.filter({ $0.role == .user }).count == 1
        let firstUserPrompt = historySource.first(where: { $0.role == .user })?.content ?? ""

        generationTask = Task {
            // 30Hz UI coalescing buffer: batches high-speed SSE chunks into ~33ms frames.
            // For automatic file requests, keep the full machine payload outside the
            // visible bubble and stream only the assistant's human-readable preface.
            var pendingContent = ""
            var pendingReasoning = ""
            var rawFileResponse = ""
            var lastFlushTime = Date.timeIntervalSinceReferenceDate

            func flushBuffers(force: Bool = false) {
                let now = Date.timeIntervalSinceReferenceDate
                guard force || (now - lastFlushTime >= 0.033) else { return }
                lastFlushTime = now
                if !pendingReasoning.isEmpty {
                    assistantMsg.reasoningContent += pendingReasoning
                    assistantMsg.thinkingDurationSeconds = Date().timeIntervalSince(startTime)
                    pendingReasoning = ""
                }
                if !pendingContent.isEmpty {
                    if automaticFileRequest != nil {
                        rawFileResponse += pendingContent
                        assistantMsg.content = AutomaticFileGeneration.visibleAssistantText(from: rawFileResponse)
                    } else {
                        assistantMsg.content += pendingContent
                    }
                    pendingContent = ""
                }
            }

            do {
                for try await delta in FreeLLMService.shared.streamCompletion(
                    messages: requestMessages,
                    modelId: modelToUse,
                    baseURL: settings.baseURL,
                    apiKey: settings.apiKey,
                    temperature: settings.temperature,
                    // Free endpoints commonly impose a lower per-response output cap.
                    // Keep each pass bounded and finish long artifacts with continuations.
                    maxTokens: automaticFileRequest.map { AutomaticFileGeneration.recommendedMaxTokens(for: $0) } ?? settings.maxTokens,
                    stream: settings.enableStreaming
                ) {
                    if Task.isCancelled { break }
                    switch delta {
                    case .reasoning(let thoughtChunk):
                        pendingReasoning += thoughtChunk
                        HapticManager.shared.streamTick(enabled: settings.hapticsEnabled)
                        flushBuffers()

                    case .content(let textChunk):
                        pendingContent += textChunk
                        HapticManager.shared.streamTick(enabled: settings.hapticsEnabled)
                        flushBuffers()

                    case .finished:
                        flushBuffers(force: true)
                    }
                }

                flushBuffers(force: true)

                if let fileRequest = automaticFileRequest {
                    var parsedPayload = AutomaticFileGeneration.parsePayload(from: rawFileResponse, expectedRequest: fileRequest)

                    // Recovery for free-model output caps and providers that occasionally
                    // ignore the machine-readable envelope. The previous assistant output
                    // is fed back as context; continuations are appended without repeating
                    // bytes already received. Classic Zero-Key gets at most one recovery
                    // call to avoid hammering its anonymous IP rate limit.
                    let configuredRecoveryAttempts = AutomaticFileGeneration.recoveryAttempts(for: fileRequest)
                    let recoveryLimit = isClassicZeroKey
                        ? min(1, configuredRecoveryAttempts)
                        : configuredRecoveryAttempts

                    if parsedPayload == nil, recoveryLimit > 0 {
                        for attempt in 1...recoveryLimit {
                            if Task.isCancelled { break }
                            assistantMsg.content = attempt == 1
                                ? "Sto completando il file richiesto…"
                                : "Sto completando il file (passaggio \(attempt + 1))…"

                            var recoveryMessages = requestMessages
                            if !rawFileResponse.isEmpty {
                                recoveryMessages.append(
                                    LLMRequestMessage(role: "assistant", text: rawFileResponse, imageBase64List: [])
                                )
                            }
                            recoveryMessages.append(
                                LLMRequestMessage(
                                    role: "user",
                                    text: AutomaticFileGeneration.recoveryInstruction(
                                        for: fileRequest,
                                        previousResponse: rawFileResponse,
                                        attempt: attempt
                                    ),
                                    imageBase64List: []
                                )
                            )

                            var recoveryResponse = ""
                            do {
                                for try await recoveryDelta in FreeLLMService.shared.streamCompletion(
                                    messages: recoveryMessages,
                                    modelId: modelToUse,
                                    baseURL: settings.baseURL,
                                    apiKey: settings.apiKey,
                                    temperature: min(settings.temperature, 0.35),
                                    maxTokens: AutomaticFileGeneration.recommendedMaxTokens(for: fileRequest),
                                    stream: settings.enableStreaming
                                ) {
                                    if Task.isCancelled { break }
                                    switch recoveryDelta {
                                    case .content(let chunk):
                                        recoveryResponse += chunk
                                    case .reasoning(let thought):
                                        pendingReasoning += thought
                                    case .finished:
                                        break
                                    }
                                }
                            } catch {
                                // Keep the first response and report a useful error only
                                // after all bounded recovery attempts have been exhausted.
                                if recoveryResponse.isEmpty { break }
                            }

                            guard !recoveryResponse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                break
                            }

                            if recoveryResponse.contains(AutomaticFileGeneration.startMarker) {
                                // A provider may regenerate a complete envelope instead of
                                // continuing. Prefer that self-contained response.
                                rawFileResponse = recoveryResponse
                            } else if rawFileResponse.contains(AutomaticFileGeneration.startMarker) {
                                rawFileResponse += recoveryResponse
                            } else {
                                // No protocol envelope in the first attempt: replace it with
                                // the explicit corrected response, not prose plus a payload.
                                rawFileResponse = recoveryResponse
                            }

                            parsedPayload = AutomaticFileGeneration.parsePayload(from: rawFileResponse, expectedRequest: fileRequest)
                            if parsedPayload != nil { break }
                        }
                    }
                    flushBuffers(force: true)

                    if let payload = parsedPayload {
                        do {
                            let generatedURL = try UniversalFileExporter.exportAutomatically(payload)
                            let attachment = try ChatFileStore.persist(sourceURL: generatedURL)
                            assistantMsg.fileAttachments = [attachment]
                            let successText = payload.assistantText.isEmpty
                                ? "Ho creato **\(attachment.fileName)**. Puoi salvarlo o condividerlo dall'allegato qui sotto."
                                : payload.assistantText
                            assistantMsg.content = classicModelRoutingNotice + successText
                        } catch {
                            let visibleText = payload.assistantText
                            let failure = "Non sono riuscito a creare l'allegato \(payload.fileName): \(error.localizedDescription)"
                            assistantMsg.content = classicModelRoutingNotice + (visibleText.isEmpty ? failure : "\(visibleText)\n\n\(failure)")
                            assistantMsg.isError = true
                        }
                    } else {
                        let visibleText = AutomaticFileGeneration.visibleAssistantText(from: rawFileResponse)
                        let providerHint = isClassicZeroKey
                            ? " Classic Zero-Key usa openai-fast e non esegue il modello FREE selezionato nel catalogo."
                            : " Il provider potrebbe aver interrotto l'output per il proprio limite di token o non aver rispettato il formato richiesto."
                        let failure = "Non sono riuscito a completare il file dopo i tentativi di continuazione.\(providerHint) Riprova con un progetto più compatto oppure configura un endpoint FREE che supporti il modello selezionato."
                        assistantMsg.content = classicModelRoutingNotice + (visibleText.isEmpty ? failure : "\(visibleText)\n\n\(failure)")
                        assistantMsg.isError = true
                    }
                }

                isStreaming = false
                streamingMessageId = nil
                isServerReachable = true
                HapticManager.shared.notify(assistantMsg.isError ? .error : .success, enabled: settings.hapticsEnabled)
                try? modelContext.save()

                if isFirstTurn, settings.autoGenerateTitles, let thread, !assistantMsg.content.isEmpty {
                    if FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey) || automaticFileRequest != nil {
                        // Avoid a second provider call after file generation. FREE tiers
                        // can have tight request limits; derive the chat title locally.
                        thread.title = FreeLLMService.shared.makeLocalChatTitle(from: firstUserPrompt)
                        try? modelContext.save()
                    } else if let smartTitle = await FreeLLMService.shared.generateChatTitle(
                        firstUserMessage: firstUserPrompt,
                        assistantReply: assistantMsg.content,
                        modelId: modelToUse,
                        baseURL: settings.baseURL,
                        apiKey: settings.apiKey
                    ) {
                        thread.title = smartTitle
                        try? modelContext.save()
                    }
                }
            } catch {
                flushBuffers(force: true)
                isStreaming = false
                streamingMessageId = nil
                if !Task.isCancelled {
                    if assistantMsg.content.isEmpty {
                        assistantMsg.content = error.localizedDescription
                        assistantMsg.isError = true
                    }
                    HapticManager.shared.notify(.error, enabled: settings.hapticsEnabled)
                    try? modelContext.save()
                }
            }
        }
    }

    private func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isStreaming = false
        streamingMessageId = nil
        try? modelContext.save()
    }

    private func appendVoiceTurn(userQuery: String, aiReply: String) {
        let targetThread: ChatThread?
        if isTemporaryChat {
            targetThread = nil
        } else if let existing = selectedThread {
            targetThread = existing
        } else {
            let newThread = ChatThread(title: String(userQuery.prefix(36)), modelId: settings.selectedModelId)
            modelContext.insert(newThread)
            selectedThread = newThread
            targetThread = newThread
        }

        let uMsg = ChatMessage(role: .user, content: userQuery, modelId: settings.selectedModelId, thread: targetThread)
        let aMsg = ChatMessage(role: .assistant, content: aiReply, modelId: settings.selectedModelId, thread: targetThread)

        if let targetThread {
            targetThread.messages.append(uMsg)
            targetThread.messages.append(aMsg)
            targetThread.updatedAt = Date()
            try? modelContext.save()
        } else {
            temporaryMessages.append(uMsg)
            temporaryMessages.append(aMsg)
        }
    }

    @discardableResult
    private func refreshModelsFromServer() async -> (count: Int, latencyMs: Int, error: String?) {
        hasCompletedModelSync = false
        isServerReachable = false
        availableModels = []
        do {
            let result = try await FreeLLMService.shared.fetchModels(baseURL: settings.baseURL, apiKey: settings.apiKey)
            availableModels = result.models
            isServerReachable = true
            hasCompletedModelSync = true

            // Reconcile saved model IDs against the live provider pool. Old catalogue
            // entries often used short aliases (e.g. claude-haiku-4.5) while current
            // APIs publish canonical IDs (e.g. anthropic/claude-haiku-4.5).
            let savedID = settings.selectedModelId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !result.models.contains(where: { $0.id.caseInsensitiveCompare(savedID) == .orderedSame }) {
                let savedTail = savedID.split(separator: "/").last.map(String.init)?.lowercased() ?? savedID.lowercased()
                let canonicalMatch = result.models.first { model in
                    let liveTail = model.id.split(separator: "/").last.map(String.init)?.lowercased() ?? model.id.lowercased()
                    return liveTail == savedTail
                }
                if let canonicalMatch {
                    settings.selectedModelId = canonicalMatch.id
                } else if FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey),
                          let classicModel = result.models.first {
                    settings.selectedModelId = classicModel.id
                } else if FreeLLMService.isFreeLLMAPIEndpoint(settings.baseURL, apiKey: settings.apiKey) {
                    let preferred = result.models.first(where: { $0.id.lowercased() == "auto" }) ?? result.models.first
                    if let preferred {
                        settings.selectedModelId = preferred.id
                    }
                } else if let firstAvailable = result.models.first {
                    settings.selectedModelId = firstAvailable.id
                }
            }
            return (result.models.count, result.latencyMs, nil)
        } catch {
            // Never keep showing a stale 436-entry list when the selected endpoint
            // cannot confirm which models are actually callable.
            availableModels = []
            isServerReachable = false
            hasCompletedModelSync = true
            return (0, 0, error.localizedDescription)
        }
    }
}
