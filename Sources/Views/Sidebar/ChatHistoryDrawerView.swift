import SwiftUI
import SwiftData

struct ChatHistoryDrawerView: View {
    let threads: [ChatThread]
    @Binding var selectedThread: ChatThread?
    @Binding var isTemporaryChat: Bool
    let isServerReachable: Bool
    let settings: AppSettings
    let onNewChat: () -> Void
    let onDeleteThread: (ChatThread) -> Void
    let onOpenSettings: () -> Void
    let onCloseDrawer: () -> Void

    @State private var searchQuery = ""
    @State private var renamingThread: ChatThread? = nil
    @State private var renameText = ""

    private var filteredThreads: [ChatThread] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return threads }
        return threads.filter { thread in
            if thread.title.lowercased().contains(q) { return true }
            return thread.messages.contains { $0.content.lowercased().contains(q) }
        }
    }

    private var pinnedThreads: [ChatThread] {
        filteredThreads.filter(\.isPinned)
    }

    private var todayThreads: [ChatThread] {
        filteredThreads.filter { !$0.isPinned && Calendar.current.isDateInToday($0.updatedAt) }
    }

    private var yesterdayThreads: [ChatThread] {
        filteredThreads.filter { !$0.isPinned && Calendar.current.isDateInYesterday($0.updatedAt) }
    }

    private var last7DaysThreads: [ChatThread] {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return filteredThreads.filter {
            !$0.isPinned &&
            !Calendar.current.isDateInToday($0.updatedAt) &&
            !Calendar.current.isDateInYesterday($0.updatedAt) &&
            $0.updatedAt >= sevenDaysAgo
        }
    }

    private var olderThreads: [ChatThread] {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return filteredThreads.filter { !$0.isPinned && $0.updatedAt < sevenDaysAgo }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Search & Compose Header
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    TextField("Cerca", text: $searchQuery)
                        .font(.subheadline)
                        .textFieldStyle(.plain)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .liquidGlassCapsule(interactive: true)

                Button {
                    HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                    onNewChat()
                    onCloseDrawer()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 38, height: 38)
                        .liquidGlassCircle(interactive: true)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Chat History Scroll List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    // Quick Action: New Chat Row
                    Button {
                        HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                        onNewChat()
                        onCloseDrawer()
                    } label: {
                        HStack(spacing: 10) {
                            ChatGPTKnotLogo(size: 20)
                            Text("Nuova chat")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .liquidGlass(cornerRadius: 14, interactive: true)
                    }
                    .buttonStyle(.plain)

                    if !pinnedThreads.isEmpty {
                        threadSection(title: "Fissate", items: pinnedThreads)
                    }
                    if !todayThreads.isEmpty {
                        threadSection(title: "Oggi", items: todayThreads)
                    }
                    if !yesterdayThreads.isEmpty {
                        threadSection(title: "Ieri", items: yesterdayThreads)
                    }
                    if !last7DaysThreads.isEmpty {
                        threadSection(title: "Ultimi 7 giorni", items: last7DaysThreads)
                    }
                    if !olderThreads.isEmpty {
                        threadSection(title: "Precedenti", items: olderThreads)
                    }

                    if filteredThreads.isEmpty {
                        VStack(spacing: 8) {
                            Text(searchQuery.isEmpty ? "Nessuna conversazione" : "Nessun risultato")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }

            Divider().opacity(0.35)

            // Bottom Profile & FreeLLMAPI Server Pill
            Button {
                HapticManager.shared.impact(.light, enabled: settings.hapticsEnabled)
                onOpenSettings()
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.2))
                            .frame(width: 34, height: 34)
                        Image(systemName: "server.rack")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color.accentColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("FreeLLMAPI")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        HStack(spacing: 5) {
                            Circle()
                                .fill((isServerReachable || !settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(isServerReachable ? "FreeLLMAPI • Connesso" : (!settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "FreeLLMAPI • Chiave Configurata" : "Configura endpoint / key"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Image(systemName: "ellipsis")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
        }
        .background(.ultraThinMaterial)
        .alert("Rinomina chat", isPresented: Binding(
            get: { renamingThread != nil },
            set: { if !$0 { renamingThread = nil } }
        )) {
            TextField("Titolo", text: $renameText)
            Button("Annulla", role: .cancel) { renamingThread = nil }
            Button("Salva") {
                if let target = renamingThread {
                    let clean = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty {
                        target.title = clean
                    }
                }
                renamingThread = nil
            }
        }
    }

    private func threadSection(title: String, items: [ChatThread]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.bottom, 2)

            ForEach(items) { thread in
                let isSelected = !isTemporaryChat && selectedThread?.id == thread.id
                Button {
                    isTemporaryChat = false
                    selectedThread = thread
                    HapticManager.shared.selection(enabled: settings.hapticsEnabled)
                    onCloseDrawer()
                } label: {
                    HStack(spacing: 8) {
                        if thread.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.accentColor)
                        }
                        Text(thread.title)
                            .font(.subheadline)
                            .lineLimit(1)
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Color.primary.opacity(0.09))
                        }
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        thread.isPinned.toggle()
                    } label: {
                        Label(thread.isPinned ? "Rimuovi dai fissati" : "Fissa in alto", systemImage: thread.isPinned ? "pin.slash" : "pin")
                    }

                    Button {
                        renameText = thread.title
                        renamingThread = thread
                    } label: {
                        Label("Rinomina", systemImage: "pencil")
                    }

                    Divider()

                    Button(role: .destructive) {
                        onDeleteThread(thread)
                    } label: {
                        Label("Elimina", systemImage: "trash")
                    }
                }
            }
        }
    }
}
