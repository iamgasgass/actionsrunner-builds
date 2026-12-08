import SwiftUI

public struct ModelPickerSheet: View {
    @Bindable public var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var selectedCategory: ModelCategory = .all
    @State private var isRefreshing: Bool = false

    public init(store: AppStore) {
        self.store = store
    }

    private var filteredModels: [LLMModelDescriptor] {
        store.availableModels.filter { model in
            let matchesCategory: Bool
            switch selectedCategory {
            case .all:
                matchesCategory = true
            case .vision:
                matchesCategory = model.supportsVision || model.category == .vision
            case .reasoning:
                matchesCategory = model.supportsReasoning || model.category == .reasoning
            default:
                matchesCategory = model.category == selectedCategory
            }

            if !matchesCategory { return false }
            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return true }
            return model.displayName.lowercased().contains(q)
                || model.id.lowercased().contains(q)
                || model.provider.lowercased().contains(q)
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidMeshBackground()

                VStack(spacing: 12) {
                    routingHeader
                    categoryTabs

                    List {
                        ForEach(filteredModels) { model in
                            modelRow(model)
                                .listRowBackground(Color.clear)
                                .listRowSeparatorTint(Color.white.opacity(0.1))
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
                .padding(.top, 6)
            }
            .navigationTitle("Catalogo Modelli (\(store.availableModels.count))")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchQuery, prompt: "Cerca tra \(store.availableModels.count) modelli FreeLLMAPI...")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task {
                            isRefreshing = true
                            await store.refreshLiveCatalog()
                            isRefreshing = false
                        }
                    } label: {
                        if isRefreshing {
                            ProgressView().tint(.cyan)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var routingHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Strategia Routing", systemImage: "arrow.triangle.branch")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.cyan)
                Spacer()
                Picker("Strategia", selection: Binding(
                    get: { store.config.routingStrategy },
                    set: { newVal in store.updateConfig { $0.routingStrategy = newVal } }
                )) {
                    ForEach(RoutingStrategy.allCases, id: \.self) { strategy in
                        Text(strategy.rawValue).tag(strategy)
                    }
                }
                .pickerStyle(.menu)
                .tint(.white)
            }

            Text(store.config.routingStrategy.subtitle)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.68))
        }
        .padding(12)
        .liquidGlassSurface(cornerRadius: 16, tintOpacity: 0.12)
        .padding(.horizontal)
    }

    private var categoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ModelCategory.allCases, id: \.self) { cat in
                    Button {
                        selectedCategory = cat
                    } label: {
                        Label(cat.rawValue, systemImage: cat.systemImage)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(selectedCategory == cat ? .black : .white)
                            .background(
                                Capsule()
                                    .fill(selectedCategory == cat ? Color.cyan : Color.white.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }

    private func modelRow(_ model: LLMModelDescriptor) -> some View {
        Button {
            store.updateConfig { $0.selectedModelID = model.id }
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)

                        if model.supportsVision {
                            Image(systemName: "eye.fill")
                                .font(.caption2)
                                .foregroundStyle(.mint)
                        }
                        if model.supportsReasoning {
                            Image(systemName: "brain")
                                .font(.caption2)
                                .foregroundStyle(.purple)
                        }
                    }

                    Text("\(model.provider) • \(model.id)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }

                Spacer()

                if model.id == store.config.selectedModelID {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.cyan)
                        .font(.title3)
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
