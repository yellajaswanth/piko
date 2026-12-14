import SwiftUI

/// The whole app: talk (or type), then let Piko file it into Obsidian.
struct DumpView: View {
    @Environment(NotesStore.self) private var store
    @State private var showSettings = false
    @FocusState private var typing: Bool
    @State private var composing = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            ZStack {
                PageBackground()
                switch store.phase {
                case .filed: receipt
                default: writer
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if store.tidier.state == .working {
                        ProgressView()
                    } else {
                        Button("Tidy today's note", systemImage: "wand.and.stars") {
                            Task { await store.tidier.tidy() }
                        }
                        .disabled(store.phase == .filing)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .alert(tidyTitle, isPresented: tidyShown) {
                if case .done = store.tidier.state {
                    if let path = store.tidier.lastPath, let link = obsidianLink(path) {
                        Button("Open in Obsidian") { openURL(link); store.tidier.dismiss() }
                    }
                    if store.tidier.canUndo { Button("Undo") { store.tidier.undo() } }
                }
                Button("OK", role: .cancel) { store.tidier.dismiss() }
            } message: {
                switch store.tidier.state {
                case .done(let summary): Text(summary + "\nA copy of the note before is in Piko › Backups.")
                case .failed(let why): Text(why)
                default: Text("")
                }
            }
            .onAppear { if !store.hasKey { showSettings = true } }
        }
        .sensoryFeedback(.success, trigger: store.phase == .filed)
    }

    // MARK: - Talking

    private var writer: some View {
        @Bindable var store = store
        let listening = store.ears.isListening
        let catchingUp = store.ears.isCatchingUp
        let filing = store.phase == .filing
        return VStack(spacing: 0) {
            if store.text.isEmpty && !listening && !catchingUp && !composing {
                Spacer()
                VStack(spacing: 14) {
                    PikoView(mood: .idle, showsShadow: false).frame(width: 150)
                    Text("What's on your mind?")
                        .font(.system(.title, design: .rounded, weight: .bold))
                    Text(store.ears.status ?? "Tap the mic and just talk. Messy is fine.\nPiko files it into \(store.vault.name).")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("or type instead") { composing = true; store.ears.problem = nil }
                        .font(.callout.weight(.medium)).padding(.top, 4)
                }
                .padding(.horizontal, 32)
                Spacer()
            } else {
                HStack(spacing: 10) {
                    PikoView(mood: filing || catchingUp ? .thinking : listening ? .listening : .idle, showsShadow: false)
                        .frame(width: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.ears.status ?? (filing ? "Filing it…" : catchingUp ? "Finishing up…" : listening ? "Listening…"
                             : store.text.isEmpty ? "What's on your mind?" : "Anything else?"))
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(.secondary)
                        if listening {
                            Text("Keeps listening if you switch apps.")
                                .font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, 8)

                TextEditor(text: $store.text)
                    .focused($typing)
                    .font(.system(.title3))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 16)
                    .disabled(listening || catchingUp || filing)
                    .opacity(filing ? 0.5 : 1)
                    .onAppear { if composing { typing = true } }
            }

            if case .failed(let why) = store.phase {
                Label(why, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .padding(.horizontal, 24).padding(.bottom, 8)
                    .onTapGesture { store.dismissError() }
            }
            if let problem = store.ears.problem {
                Text(problem).font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 24).padding(.bottom, 8)
            }

            controls
        }
    }

    private var controls: some View {
        let listening = store.ears.isListening
        let filing = store.phase == .filing || store.ears.isCatchingUp
        let canFile = !store.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !filing
        return HStack(spacing: 16) {
            if canFile && !listening {
                Button("Clear", systemImage: "xmark") { store.startOver(); typing = false; composing = false }
                    .labelStyle(.iconOnly).font(.title3)
                    .frame(width: 56, height: 56)
                    .buttonStyle(.glass).tint(.primary)
            }

            Button {
                typing = false
                Task { await store.toggleMic() }
            } label: {
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .frame(width: 84, height: 84)
                    .foregroundStyle(.white)
                    .background(listening ? Color.red : Theme.amber, in: .circle)
                    .shadow(color: (listening ? Color.red : Theme.amber).opacity(0.4), radius: listening ? 18 : 8)
                    .symbolEffect(.pulse, isActive: listening)
            }
            .disabled(filing)
            .accessibilityLabel(listening ? "Stop listening" : "Talk")

            if canFile && !listening {
                Button {
                    typing = false
                    Task { await store.file() }
                } label: {
                    Label("File it", systemImage: "tray.and.arrow.down.fill")
                        .font(.headline)
                        .frame(height: 56).padding(.horizontal, 6)
                }
                .buttonStyle(.glassProminent)
            }
        }
        .padding(.vertical, 20)
        .animation(.snappy, value: canFile && !listening)
    }

    // MARK: - Filed

    private var receipt: some View {
        let plan = store.plan
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        PikoView(mood: .happy, showsShadow: false).frame(width: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Out of your head.")
                                .font(.system(.title2, design: .rounded, weight: .bold))
                            Text(plan?.summary ?? "").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 8)

                    ForEach(plan?.notes ?? [], id: \.self) { note in
                        NoteCard(note: note, isNew: store.newNotes.contains(note.path), link: obsidianLink(note.path))
                    }

                    if !store.added.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(store.added, id: \.self) { item in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: item.kind == .reminder ? "checklist" : "calendar")
                                        .foregroundStyle(item.problem == nil ? Theme.amber : .secondary)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(.subheadline.weight(.semibold))
                                        Text(item.problem ?? "\(item.kind == .reminder ? "Reminders" : "Calendar") · \(item.when)")
                                            .font(.caption).foregroundStyle(item.problem == nil ? .secondary : Color.red)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.background.secondary, in: .rect(cornerRadius: 20))
                    }

                    if let learned = plan?.learned, !learned.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Learned how you like things", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.amber)
                            ForEach(learned, id: \.self) { Text("• " + $0).font(.subheadline) }
                            Text("Saved to Piko's preferences. Edit them in Settings.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.amber.opacity(0.1), in: .rect(cornerRadius: 20))
                    }
                }
                .padding(20)
            }
            Button {
                store.startOver()
                composing = false
            } label: {
                Label("Talk again", systemImage: "mic.fill").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .padding(20)
        }
    }

    @Environment(\.openURL) private var openURL

    private var tidyTitle: String {
        if case .failed = store.tidier.state { return "Couldn't tidy" }
        return "Today's note is tidy"
    }

    private var tidyShown: Binding<Bool> {
        Binding(get: {
            switch store.tidier.state { case .done, .failed: true; default: false }
        }, set: { if !$0 { store.tidier.dismiss() } })
    }

    private func obsidianLink(_ path: String) -> URL? {
        guard store.vault.isPicked else { return nil }
        var c = URLComponents(string: "obsidian://open")!
        c.queryItems = [.init(name: "vault", value: store.vault.root.lastPathComponent),
                        .init(name: "file", value: path)]
        return c.url
    }
}

private struct NoteCard: View {
    var note: FilingPlan.Note
    var isNew: Bool
    var link: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        let parts = note.path.replacingOccurrences(of: ".md", with: "").split(separator: "/")
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: isNew ? "doc.badge.plus" : "doc.text").foregroundStyle(Theme.amber)
                Text(parts.last.map(String.init) ?? note.path).font(.headline)
                Text("› " + note.section).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if link != nil { Image(systemName: "arrow.up.forward.app").foregroundStyle(.tertiary) }
            }
            if parts.count > 1 {
                Text(parts.dropLast().joined(separator: " / ") + (isNew ? " · new note" : ""))
                    .font(.caption).foregroundStyle(.secondary)
            } else if isNew {
                Text("new note").font(.caption).foregroundStyle(.secondary)
            }
            Text(LocalizedStringKey(Self.pretty(note.content))).font(.subheadline)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 20))
        .contentShape(.rect)
        .onTapGesture { if let link { openURL(link) } }
    }

    /// Shows markdown tasks and bullets the way Obsidian would.
    static func pretty(_ md: String) -> String {
        md.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            var l = String(line)
            for (from, to) in [("- [ ] ", "☐ "), ("- [x] ", "☑ "), ("- ", "• "), ("* ", "• ")] where l.hasPrefix(from) {
                l = to + l.dropFirst(from.count); break
            }
            return l
        }.joined(separator: "\n")
    }
}
