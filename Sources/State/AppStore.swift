import Foundation
import Observation

@MainActor
@Observable
public final class AppStore {
    public var conversations: [Conversation] = []
    public var activeConversationID: UUID
    public var config: AppConfiguration
    public var availableModels: [LLMModelDescriptor]

    public var draftPrompt: String = ""
    public var pendingAttachments: [ChatAttachment] = []
    public var isGenerating: Bool = false
    public var errorMessage: String?

    public var serverReachable: Bool?
    public var lastPingMs: Int?
    public var liveModelCount: Int = 436

    public var isSidebarOpen: Bool = false
    public var isModelPickerPresented: Bool = false
    public var isSettingsPresented: Bool = false
    public var isVoiceModePresented: Bool = false
    public var activeStudioArtifact: ArtifactItem?

    private let apiClient = FreeLLMAPIClient()
    private let persistence = PersistenceStore()
    private var activeStreamTask: Task<Void, Never>?

    public init() {
        let loadedConfig = persistence.loadConfig()
        var loadedConversations = persistence.loadConversations()

        if loadedConversations.isEmpty {
            let starter = Conversation(title: "Nuova Chat")
            loadedConversations = [starter]
        }

        self.config = loadedConfig
        self.conversations = loadedConversations
        self.activeConversationID = loadedConversations[0].id
        self.availableModels = ModelCatalog.defaultCatalog436()
        self.liveModelCount = self.availableModels.count
    }

    public var activeConversation: Conversation {
        conversations.first(where: { $0.id == activeConversationID }) ?? conversations[0]
    }

    public var selectedModel: LLMModelDescriptor {
        availableModels.first(where: { $0.id == config.selectedModelID })
            ?? ModelCatalog.curatedFlagships.first!
    }

    public func createNewConversation() {
        cancelGeneration()
        let fresh = Conversation(title: "Nuova Chat", preferredModelID: config.selectedModelID)
        conversations.insert(fresh, at: 0)
        activeConversationID = fresh.id
        isSidebarOpen = false
        persistence.saveConversations(conversations)
    }

    public func selectConversation(_ id: UUID) {
        cancelGeneration()
        activeConversationID = id
        isSidebarOpen = false
    }

    public func deleteConversation(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        if conversations.isEmpty {
            let fallback = Conversation(title: "Nuova Chat")
            conversations = [fallback]
        }
        if !conversations.contains(where: { $0.id == activeConversationID }) {
            activeConversationID = conversations[0].id
        }
        persistence.saveConversations(conversations)
    }

    public func clearAllConversations() {
        cancelGeneration()
        let fresh = Conversation(title: "Nuova Chat")
        conversations = [fresh]
        activeConversationID = fresh.id
        persistence.saveConversations(conversations)
    }

    public func updateConfig(_ mutate: (inout AppConfiguration) -> Void) {
        mutate(&config)
        config.serverBaseURL = FreeLLMAPIClient.normalizeBaseURL(config.serverBaseURL)
        persistence.saveConfig(config)
    }

    public func refreshLiveCatalog() async {
        do {
            let result = try await apiClient.fetchLiveModels(
                baseURL: config.serverBaseURL,
                apiKey: config.apiKey
            )
            serverReachable = true
            lastPingMs = result.pingMs

            if !result.models.isEmpty {
                var merged = result.models
                let liveIDs = Set(merged.map(\.id))
                for fallback in ModelCatalog.defaultCatalog436() where !liveIDs.contains(fallback.id) {
                    merged.append(fallback)
                }
                availableModels = merged
                liveModelCount = result.models.count
            }
        } catch {
            serverReachable = false
            lastPingMs = nil
        }
    }

    public func resolveRoutingCandidates(hasImages: Bool) -> [LLMModelDescriptor] {
        let pool = hasImages
            ? availableModels.filter(\.supportsVision)
            : availableModels

        let effectivePool = pool.isEmpty ? availableModels : pool

        switch config.routingStrategy {
        case .pinnedModel:
            let primary = selectedModel
            let backups = effectivePool.filter { $0.id != primary.id }.prefix(2)
            return [primary] + backups

        case .codingFocused:
            let coders = effectivePool
                .filter { $0.category == .coding }
                .sorted { $0.priorityScore > $1.priorityScore }
            return Array((coders.isEmpty ? effectivePool : coders).prefix(4))

        case .deepReasoning:
            let thinkers = effectivePool
                .filter { $0.supportsReasoning || $0.category == .reasoning }
                .sorted { $0.priorityScore > $1.priorityScore }
            return Array((thinkers.isEmpty ? effectivePool : thinkers).prefix(4))

        case .lowestLatency:
            let fast = effectivePool
                .filter { $0.category == .fast }
                .sorted { $0.priorityScore > $1.priorityScore }
            return Array((fast.isEmpty ? effectivePool : fast).prefix(4))

        case .smartAuto:
            var ordered: [LLMModelDescriptor] = []
            if !hasImages || selectedModel.supportsVision {
                ordered.append(selectedModel)
            }
            let topRanked = effectivePool
                .filter { $0.id != selectedModel.id }
                .sorted { $0.priorityScore > $1.priorityScore }
                .prefix(3)
            ordered.append(contentsOf: topRanked)
            return ordered
        }
    }

    public func sendCurrentPrompt(overrideText: String? = nil, onAssistantCompleted: (@MainActor (String) -> Void)? = nil) {
        let rawText = overrideText ?? draftPrompt
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !pendingAttachments.isEmpty else { return }
        guard !isGenerating else { return }

        errorMessage = nil
        let attachmentsToSend = pendingAttachments
        if overrideText == nil {
            draftPrompt = ""
            pendingAttachments = []
        }

        guard let convIndex = conversations.firstIndex(where: { $0.id == activeConversationID }) else { return }

        let userMessage = ChatMessage(
            role: .user,
            content: trimmed.isEmpty ? "Analizza gli allegati" : trimmed,
            attachments: attachmentsToSend
        )
        conversations[convIndex].messages.append(userMessage)
        conversations[convIndex].updatedAt = Date()

        if conversations[convIndex].messages.count == 1 {
            conversations[convIndex].title = String(userMessage.content.prefix(42))
        }

        let assistantID = UUID()
        let placeholder = ChatMessage(
            id: assistantID,
            role: .assistant,
            content: "",
            modelUsed: selectedModel.displayName,
            providerUsed: selectedModel.provider,
            isStreaming: true
        )
        conversations[convIndex].messages.append(placeholder)
        isGenerating = true

        let historySnapshot = Array(conversations[convIndex].messages.dropLast())
        let hasImages = attachmentsToSend.contains { $0.kind == .image }
        let candidates = resolveRoutingCandidates(hasImages: hasImages)
        let targetConvID = conversations[convIndex].id

        activeStreamTask = Task { [weak self] in
            guard let self else { return }
            let startClock = ContinuousClock.now
            var buffer = ""
            var lastUIUpdate = ContinuousClock.now
            var resolvedModelName = candidates.first?.displayName ?? self.selectedModel.displayName
            var resolvedProviderName = candidates.first?.provider ?? self.selectedModel.provider

            do {
                let stream = await self.apiClient.streamChatCompletion(
                    baseURL: self.config.serverBaseURL,
                    apiKey: self.config.apiKey,
                    systemPrompt: self.config.systemPrompt,
                    history: historySnapshot,
                    candidateModels: candidates,
                    temperature: self.config.temperature
                )

                for try await delta in stream {
                    if Task.isCancelled { break }
                    buffer += delta.textDelta
                    resolvedModelName = delta.resolvedModel
                    resolvedProviderName = delta.resolvedProvider

                    if lastUIUpdate.duration(to: ContinuousClock.now) >= .milliseconds(32) {
                        self.updateAssistantMessage(
                            conversationID: targetConvID,
                            messageID: assistantID,
                            content: buffer,
                            model: resolvedModelName,
                            provider: resolvedProviderName,
                            isStreaming: true,
                            latencyMs: nil
                        )
                        lastUIUpdate = ContinuousClock.now
                    }
                }

                let totalDuration = startClock.duration(to: ContinuousClock.now)
                let latencyMs = Int(totalDuration.components.seconds * 1000)
                    + Int(totalDuration.components.attoseconds / 1_000_000_000_000_000)

                let extractedArtifacts = Self.extractArtifacts(from: buffer)

                self.updateAssistantMessage(
                    conversationID: targetConvID,
                    messageID: assistantID,
                    content: buffer,
                    model: resolvedModelName,
                    provider: resolvedProviderName,
                    isStreaming: false,
                    latencyMs: max(1, latencyMs),
                    artifacts: extractedArtifacts
                )

                self.isGenerating = false
                self.persistence.saveConversations(self.conversations)

                if self.config.autoOpenCodingStudio, let firstPreviewable = extractedArtifacts.first(where: \.language.supportsLivePreview) {
                    self.activeStudioArtifact = firstPreviewable
                }

                onAssistantCompleted?(buffer)
            } catch {
                self.isGenerating = false
                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                    self.updateAssistantMessage(
                        conversationID: targetConvID,
                        messageID: assistantID,
                        content: buffer.isEmpty ? "⚠️ \(error.localizedDescription)" : buffer,
                        model: resolvedModelName,
                        provider: resolvedProviderName,
                        isStreaming: false,
                        latencyMs: nil
                    )
                    self.persistence.saveConversations(self.conversations)
                }
            }
        }
    }

    public func cancelGeneration() {
        activeStreamTask?.cancel()
        activeStreamTask = nil
        isGenerating = false

        if let convIndex = conversations.firstIndex(where: { $0.id == activeConversationID }),
           let lastIndex = conversations[convIndex].messages.indices.last,
           conversations[convIndex].messages[lastIndex].isStreaming {
            conversations[convIndex].messages[lastIndex].isStreaming = false
            conversations[convIndex].messages[lastIndex].artifacts = Self.extractArtifacts(
                from: conversations[convIndex].messages[lastIndex].content
            )
            persistence.saveConversations(conversations)
        }
    }

    private func updateAssistantMessage(
        conversationID: UUID,
        messageID: UUID,
        content: String,
        model: String,
        provider: String,
        isStreaming: Bool,
        latencyMs: Int?,
        artifacts: [ArtifactItem] = []
    ) {
        guard let cIdx = conversations.firstIndex(where: { $0.id == conversationID }),
              let mIdx = conversations[cIdx].messages.firstIndex(where: { $0.id == messageID }) else {
            return
        }
        conversations[cIdx].messages[mIdx].content = content
        conversations[cIdx].messages[mIdx].modelUsed = model
        conversations[cIdx].messages[mIdx].providerUsed = provider
        conversations[cIdx].messages[mIdx].isStreaming = isStreaming
        if let latencyMs {
            conversations[cIdx].messages[mIdx].latencyMs = latencyMs
        }
        if !artifacts.isEmpty {
            conversations[cIdx].messages[mIdx].artifacts = artifacts
        }
    }

    public nonisolated static func extractArtifacts(from markdown: String) -> [ArtifactItem] {
        let lines = markdown.components(separatedBy: .newlines)
        var artifacts: [ArtifactItem] = []
        var inCodeBlock = false
        var currentFenceLang = "text"
        var currentLines: [String] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if !inCodeBlock {
                    inCodeBlock = true
                    currentFenceLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    currentLines = []
                } else {
                    inCodeBlock = false
                    let codeBody = currentLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                    if codeBody.count >= 24 {
                        let lang = ArtifactLanguage.fromFence(currentFenceLang)
                        let index = artifacts.count + 1
                        artifacts.append(
                            ArtifactItem(
                                title: "\(lang.displayName) #\(index)",
                                language: lang,
                                code: codeBody
                            )
                        )
                    }
                    currentLines = []
                }
            } else if inCodeBlock {
                currentLines.append(line)
            }
        }
        return artifacts
    }
}
