import SwiftUI

struct ModelPickerSheetView: View {
    @Binding var selectedModelId: String
    @Binding var models: [AIModelInfo]
    let settings: AppSettings
    let onRefreshModels: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selectedCategory: ModelCategory? = nil
    @State private var customModelInput = ""
    @State private var isRefreshing = false

    var filteredModels: [AIModelInfo] {
        models.filter { model in
            let matchesCategory = (selectedCategory == nil || model.category == selectedCategory)
            if !matchesCategory { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return true }
            return model.name.lowercased().contains(q) ||
                   model.id.lowercased().contains(q) ||
                   model.description.lowercased().contains(q) ||
                   model.provider.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Free Models Live Sync Header Pill
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Text("\(models.count) modelli FREE disponibili (freellmapi.co/models)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: false, tint: .green)
                    .padding(.horizontal)

                    // Category Filter Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            categoryPill(title: "Tutti (\(models.count))", category: nil)
                            ForEach(ModelCategory.allCases, id: \.self) { cat in
                                let count = models.filter { $0.category == cat }.count
                                if count > 0 {
                                    categoryPill(title: "\(cat.rawValue) (\(count))", category: cat)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }

                    // Custom Model ID Quick Input (for any freellmapi backend model)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ID Modello Personalizzato (FreeLLMAPI)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            TextField("es. gpt-4o, deepseek-r1, claude-3-7-sonnet...", text: $customModelInput)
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

                    // Categorized Model Cards
                    ForEach(ModelCategory.allCases, id: \.self) { category in
                        let catModels = filteredModels.filter { $0.category == category }
                        if !catModels.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(category.rawValue)
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal)

                                VStack(spacing: 10) {
                                    ForEach(catModels) { model in
                                        modelRow(model)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(AuroraGlassBackdrop(style: settings.glassBackdropStyle))
            .searchable(text: $searchText, prompt: "Cerca modello AI FREE...")
            .navigationTitle("Modelli FREE")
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

    private func categoryPill(title: String, category: ModelCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation(.spring(response: 0.28)) {
                selectedCategory = category
            }
            HapticManager.shared.selection(enabled: settings.hapticsEnabled)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background {
                    if isSelected {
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

                        if model.isFree {
                            badge("FREE", tint: .green)
                        }
                        if model.supportsReasoning {
                            badge("Reasoning", tint: .purple)
                        }
                        if model.supportsVision {
                            badge("Vision", tint: .blue)
                        }
                    }

                    Text(model.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 8) {
                        Text(model.id)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                        Text("• \(model.contextWindow)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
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
