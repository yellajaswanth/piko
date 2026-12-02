import SwiftUI

/// Slide-in conversation list, like the ChatGPT / Claude sidebar.
struct HistoryDrawer: View {
    @Environment(ChatStore.self) private var store
    var onClose: () -> Void
    var onDesk: () -> Void = {}
    @State private var query = ""

    private var filtered: [Conversation] {
        let all = store.conversations.sorted { $0.updated > $1.updated }
        guard !query.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.preview.localizedCaseInsensitiveContains(query) }
    }

    private var sections: [(String, [Conversation])] {
        let cal = Calendar.current
        var pinned: [Conversation] = [], today: [Conversation] = [], week: [Conversation] = [], older: [Conversation] = []
        for c in filtered {
            if c.pinned { pinned.append(c) }
            else if cal.isDateInToday(c.updated) { today.append(c) }
            else if c.updated > cal.date(byAdding: .day, value: -7, to: .now)! { week.append(c) }
            else { older.append(c) }
        }
        return [("Pinned", pinned), ("Today", today), ("This week", week), ("Earlier", older)].filter { !$0.1.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                PikoView(mood: .idle, showsShadow: false).frame(width: 40, height: 38)
                Text("Piko").font(.system(.title2, design: .rounded, weight: .bold))
                Spacer()
            }
            .padding(.horizontal, 20).padding(.top, 12)

            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search chats", text: $query)
            }
            .padding(.horizontal, 14).frame(height: 42)
            .background(Color(.tertiarySystemFill), in: .capsule)
            .padding(16)

            Button {
                store.newChat(); onClose()
            } label: {
                Label("New chat", systemImage: "square.and.pencil")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).frame(height: 44)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)

            Button(action: onDesk) {
                Label("Desk display", systemImage: "sun.horizon")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).frame(height: 44)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
            .accessibilityHint("Clock, weather and today's quote, with Piko")

            List {
                ForEach(sections, id: \.0) { title, items in
                    Section(title) {
                        ForEach(items) { c in
                            row(c)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            Divider()
            HStack(spacing: 12) {
                Image(systemName: "lock.shield.fill").foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 1) {
                    Text("All chats stay on this iPhone").font(.footnote.weight(.semibold))
                    Text("Outbox: 0 waiting to upload").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "gearshape").font(.title3).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .background(Color(.secondarySystemBackground).ignoresSafeArea())
    }

    private func row(_ c: Conversation) -> some View {
        Button {
            store.open(c); onClose()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let tier = c.messages.compactMap(\.route).map(\.tier).max(by: { $0.rank < $1.rank }) {
                        Image(systemName: tier.symbol).font(.caption2).foregroundStyle(Theme.tierColor(tier))
                    }
                    Text(c.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Text(c.preview).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(c.id == store.currentID ? Color(.tertiarySystemFill) : Color.clear)
        .swipeActions {
            Button(role: .destructive) { store.delete(c) } label: { Label("Delete", systemImage: "trash") }
            Button { store.togglePin(c) } label: { Label(c.pinned ? "Unpin" : "Pin", systemImage: "pin") }.tint(Theme.amber)
        }
    }
}

private extension PrivacyTier {
    var rank: Int { switch self { case .public: 0; case .personal: 1; case .private: 2 } }
}
