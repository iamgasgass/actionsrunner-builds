import SwiftUI

struct ModelPickerSheetView: View {
    @Binding var selectedModelId: String
    @Binding var models: [AIModelInfo]
    let settings: AppSettings
    let onRefreshModels: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selectedCategory: ModelCategory? = nil
    @State private var onlyFeatured = false
    @State private var onlyVision = false
    @State private var onlyTools = false
    @State private var onlyAudio = false
    @State private var customModelInput = ""
    @State private var isRefreshing = false

    private var recentModels: [AIModelInfo] {
        settings.recentModelIds.compactMap { recentId in
            models.first(where: { $0.id.lowercased() == recentId.lowercased() })
        }
    }

    private var usesClassicZeroKey: Bool {
        FreeLLMService.isClassicZeroKeyEndpoint(settings.baseURL, apiKey: settings.apiKey)
    }

    private var isUnfiltered: Bool {
        selectedCategory == nil && !onlyFeatured && !onlyVision && !onlyTools && !onlyAudio &&
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var filteredModels: [AIModelInfo] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return models.filter { model in
            if onlyFeatured && !model.isFeatured { return false }
            if onlyVision && !model.supportsVision { return false }
            if onlyTools && !model.supportsTools { return false }
            if onlyAudio && !model.supportsAudio { return false }
            if let selectedCategory, model.category != selectedCategory { return false }
            if q.isEmpty { return true }
            return model.searchIndex.contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                    // Catalog availability is intentionally separated from backend availability.
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(models.count) modelli nel catalogo locale")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            if usesClassicZeroKey {
                                Text("Classic Zero-Key: openai-fast (solo testo), per tutte le selezioni")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Il provider configurato determina quali ID modello sono supportati")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: false, tint: .green)
                    .padding(.horizontal)

                    // Category & Capability Filter Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterPill(
                                title: "Tutti (\(models.count))",
                                isActive: selectedCategory == nil && !onlyFeatured && !onlyVision && !onlyTools && !onlyAudio
                            ) {
                                selectedCategory = nil
                                onlyFeatured = false
                                onlyVision = false
                                onlyTools = false
                                onlyAudio = false
                            }

                            filterPill(
                                title: "In Evidenza (\(models.filter(\.isFeatured).count))",
                                isActive: onlyFeatured
                            ) {
                                onlyFeatured.toggle()
                            }

                            filterPill(
                                title: "Vision",
                                isActive: onlyVision
                            ) {
                                onlyVision.toggle()
                            }

                            filterPill(
                                title: "Tools",
                                isActive: onlyTools
                            ) {
                                onlyTools.toggle()
                            }

                            filterPill(
                                title: "Audio",
                                isActive: onlyAudio
                            ) {
                                onlyAudio.toggle()
                            }

                            ForEach(ModelCategory.allCases, id: \.self) { cat in
                                let count = models.filter { $0.category == cat }.count
                                if count > 0 {
                                    filterPill(
                                        title: "\(cat.rawValue) (\(count))",
                                        isActive: selectedCategory == cat
                                    ) {
                                        selectedCategory = (selectedCategory == cat) ? nil : cat
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }

                    // Custom Model ID Quick Input
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ID Modello Personalizzato")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            TextField("es. gemini-3.8-flash, glm-5.3:free, gpt-5.6-luna...", text: $customModelInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.subheadline.monospaced())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .liquidGlass(cornerRadius: 14)

                            Button("Usa") {
                                let clean = customModelInput.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !clean.isEmpty else { return }
                                if !models.contains(where: { $0.id.lowercased() == clean.lowercased() }) {
                                    models.insert(AIModelInfo.infer(from: clean), at: 0)
                                }
                                selectedModelId = clean
                                HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                                dismiss()
                            }
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .disabled(customModelInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.horizontal)

                    // Recently Used Models Quick Section
                    if isUnfiltered && recentModels.count > 1 {
                        Text("Recenti")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                            .padding(.top, 4)

                        ForEach(recentModels) { model in
                            modelRow(model)
                                .padding(.horizontal)
                        }
                    }

                    // Categorized Model Cards
                    ForEach(ModelCategory.allCases, id: \.self) { category in
                        let catModels = filteredModels.filter { $0.category == category }
                        if !catModels.isEmpty {
                            Text("\(category.rawValue) (\(catModels.count))")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                                .padding(.top, 4)

                            ForEach(catModels) { model in
                                modelRow(model)
                                    .padding(.horizontal)
                            }
                        }
                    }

                    if filteredModels.isEmpty {
                        VStack(spacing: 8) {
                            Text("Nessun modello corrisponde ai filtri")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(AuroraGlassBackdrop(style: settings.glassBackdropStyle))
            .searchable(text: $searchText, prompt: "Cerca tra \(models.count) modelli...")
            .navigationTitle("Catalogo Modelli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            isRefreshing = true
                            await onRefreshModels()
                            isRefreshing = false
                        }
                    } label: {
                        if isRefreshing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
        }
    }

    private func filterPill(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.28)) {
                action()
            }
            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isActive ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background {
                    if isActive {
                        Capsule().fill(Color.accentColor)
                    }
                }
                .liquidGlassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func modelRow(_ model: AIModelInfo) -> some View {
        let isSelected = selectedModelId.lowercased() == model.id.lowercased()

        return Button {
            selectedModelId = model.id
            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
            dismiss()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(model.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        badge(usesClassicZeroKey ? "openai-fast" : "CATALOGO", tint: usesClassicZeroKey ? .purple : .green)

                        if !usesClassicZeroKey && model.supportsTools {
                            badge("Tools", tint: .orange)
                        }
                        if !usesClassicZeroKey && model.supportsReasoning {
                            badge("Reasoning", tint: .purple)
                        }
                        if !usesClassicZeroKey && model.supportsVision {
                            badge("Vision", tint: .blue)
                        }
                        if !usesClassicZeroKey && model.supportsAudio {
                            badge("Audio", tint: .pink)
                        }
                    }

                    Text(model.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 6) {
                        Text(model.id)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Text("• \(model.provider)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Text("• \(model.contextWindow)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
            }
            .padding(14)
            .liquidGlass(cornerRadius: 18, interactive: true, tint: isSelected ? .accentColor : nil)
        }
        .buttonStyle(.plain)
    }

    private func badge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.15), in: Capsule())
    }
}
