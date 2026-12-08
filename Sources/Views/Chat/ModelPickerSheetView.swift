import SwiftUI

struct ModelPickerSheetView: View {
    @Binding var selectedModelId: String
    @Binding var models: [AIModelInfo]
    let settings: AppSettings
    let onRefreshModels: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var customModelInput = ""
    @State private var isRefreshing = false

    var filteredModels: [AIModelInfo] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return models
        }
        let query = searchText.lowercased()
        return models.filter {
            $0.name.lowercased().contains(query) ||
            $0.id.lowercased().contains(query) ||
            $0.description.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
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
            .searchable(text: $searchText, prompt: "Cerca modello AI...")
            .navigationTitle("Scegli Modello")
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
