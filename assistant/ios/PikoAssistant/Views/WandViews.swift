import SwiftUI

/// The ✨ menu: tidy and polish a day's note, ask for a specific change, or undo.
struct WandMenu: View {
    @Environment(NotesStore.self) private var store
    @State private var asking = false

    var body: some View {
        let tidier = store.tidier
        Group {
            if tidier.state == .working {
                ProgressView()
            } else {
                Menu {
                    Button("Tidy & polish today", systemImage: "wand.and.stars") {
                        Task { await tidier.tidy() }
                    }
                    Button("Ask for a change…", systemImage: "text.bubble") { asking = true }
                    Button("Tidy & polish yesterday", systemImage: "calendar.badge.clock") {
                        Task { await tidier.tidy(day: Calendar.current.date(byAdding: .day, value: -1, to: .now)!) }
                    }
                    if tidier.canUndo {
                        Divider()
                        Button("Undo last change", systemImage: "arrow.uturn.backward") { tidier.undo() }
                    }
                } label: {
                    Label("Tidy", systemImage: "wand.and.stars")
                }
                .disabled(store.phase == .filing)
            }
        }
        .sheet(isPresented: $asking) { ChangeRequestView() }
        .sheet(isPresented: Binding(get: { tidier.state == .done }, set: { if !$0 { tidier.dismiss() } })) {
            TidyResultView()
        }
    }
}

/// "Ask for a change…": say or type what to adjust in today's note.
struct ChangeRequestView: View {
    @Environment(NotesStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @FocusState private var focused: Bool

    private let examples = [
        "Merge the two decision-log lines",
        "\"blogger\" should be \"logger\" everywhere",
        "Remove the line \"My question is going on\"",
        "Mark the RunPods task done",
        "Move the coaching notes under a Career section",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What should change?", text: $request, axis: .vertical)
                        .lineLimit(3...8)
                        .focused($focused)
                } header: {
                    Text("Today's note: \(store.vault.dailyPath(for: .now))")
                } footer: {
                    Text("Tap the mic on the keyboard to say it. Piko changes only what you ask, keeps a backup, and shows you what changed.")
                }
                Section("For example") {
                    ForEach(examples, id: \.self) { example in
                        Button(example) { request = example }
                            .font(.callout)
                    }
                }
            }
            .navigationTitle("Change today's note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Change") {
                        let request = request
                        dismiss()
                        Task { await store.tidier.tidy(request: request) }
                    }
                    .disabled(request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }
}

/// What a tidy or change did, with Undo and a link to the note.
struct TidyResultView: View {
    @Environment(NotesStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        let tidier = store.tidier
        let result = tidier.result
        NavigationStack {
            List {
                Section {
                    Text(result?.summary ?? "Done.").font(.body)
                } footer: {
                    Text("A copy of the note before is in Files › On My iPhone › Piko › Backups.")
                }
                list("Changed", systemImage: "pencil", result?.changes ?? [])
                list("Removed", systemImage: "minus.circle", result?.removed ?? [])
                list("Worth checking", systemImage: "questionmark.circle", result?.questions ?? [])
            }
            .navigationTitle(tidier.resultDay == Vault.dayString(.now) ? "Today's note" : tidier.resultDay)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { tidier.dismiss() } }
                ToolbarItem(placement: .bottomBar) {
                    if tidier.canUndo { Button("Undo", systemImage: "arrow.uturn.backward") { tidier.undo() } }
                }
                ToolbarItem(placement: .bottomBar) {
                    if let link = obsidianLink {
                        Button("Open in Obsidian", systemImage: "arrow.up.forward.app") { openURL(link); tidier.dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func list(_ title: String, systemImage: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items, id: \.self) { Text($0).font(.callout) }
            } header: {
                Label(title, systemImage: systemImage)
            }
        }
    }

    private var obsidianLink: URL? {
        guard store.vault.isPicked, let path = store.tidier.lastPath else { return nil }
        var c = URLComponents(string: "obsidian://open")!
        c.queryItems = [.init(name: "vault", value: store.vault.root.lastPathComponent), .init(name: "file", value: path)]
        return c.url
    }
}
