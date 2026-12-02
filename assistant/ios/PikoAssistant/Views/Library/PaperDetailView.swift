import SwiftUI

struct PaperDetailView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case highlights = "Highlights", notes = "Notes", obsidian = "Obsidian"
        var id: String { rawValue }
    }

    @Environment(LifeStore.self) private var life
    var paperID: Paper.ID
    @State private var pane: Pane = .highlights

    private var paper: Paper? { life.papers.first { $0.id == paperID } }

    var body: some View {
        if let p = paper {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    hero(p)
                    tldr(p)
                    Picker("View", selection: $pane) {
                        ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    switch pane {
                    case .highlights: highlights(p)
                    case .notes: notes(p)
                    case .obsidian: obsidian(p)
                    }
                }
                .padding(.vertical, 12)
                .animation(.snappy, value: pane)
            }
            .background(PageBackground(tint: p.cover.0))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Quiz me", systemImage: "questionmark.bubble") {}
                        Button("Find related papers", systemImage: "point.3.connected.trianglepath.dotted") {}
                        Button("Open in Obsidian", systemImage: "diamond") {}
                    } label: { Image(systemName: "ellipsis") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {} label: { Label("Ask Piko", systemImage: "sparkles").lineLimit(1).frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(Theme.ink)
                    Button {} label: {
                        Label(p.shelf == .done ? "Read again" : "Read p. \(max(p.page, 1))", systemImage: "book.fill")
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).tint(Domain.learn.color)
                }
                .controlSize(.large)
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
    }

    private func hero(_ p: Paper) -> some View {
        HStack(alignment: .top, spacing: 16) {
            PaperCover(paper: p, width: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text(p.title).font(.system(.title3, design: .rounded, weight: .bold))
                Text(p.authors).font(.subheadline).foregroundStyle(.secondary)
                Text("\(p.venue) \(String(p.year)) · arXiv \(p.arxiv)").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Ring(progress: p.progress, color: Domain.learn.color, lineWidth: 5).frame(width: 22, height: 22)
                    Text("\(Int(p.progress * 100))% · \(p.lastRead)").font(.caption.weight(.semibold))
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 20)
    }

    private func tldr(_ p: Paper) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PikoView(mood: .idle, weather: .pointing, showsShadow: false).frame(width: 40, height: 38)
                    Text("Piko's TL;DR").font(.headline)
                    Spacer()
                    Chip(text: "Public", color: Theme.tierColor(.public), symbol: "globe")
                }
                ForEach(p.tldr, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Domain.learn.color).frame(width: 6, height: 6)
                        Text(LocalizedStringKey(line)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder private func highlights(_ p: Paper) -> some View {
        if p.highlights.isEmpty {
            Card { PikoSays(text: "No highlights yet. Select text while reading and tap **Highlight** — it'll show up here and in Obsidian.") }
        }
        ForEach(p.highlights) { h in
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Avatar(person: h.by, size: 24)
                        Text(h.by.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("p. \(h.page)").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("“\(h.text)”")
                        .font(.system(.body, design: .serif))
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Capsule().fill(h.by.color).frame(width: 3) }
                    if let n = h.note {
                        Label(n, systemImage: "text.bubble").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func notes(_ p: Paper) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Avatar(person: LifeStore.me, size: 24); Text("My notes").font(.headline); Spacer()
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.tierColor(.personal)) }
                    Text(p.myNotes.isEmpty ? "Nothing yet." : p.myNotes).font(.body)
                        .foregroundStyle(p.myNotes.isEmpty ? .secondary : .primary)
                }
            }
            if p.shelf == .reading, p.highlights.contains(where: { $0.by != LifeStore.me }) {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Avatar(person: LifeStore.priya, size: 24); Text("Priya's notes").font(.headline) }
                        Text("Presenting §3.2 on Thursday. Anyone have a good intuition for why scaling by √dₖ stabilizes softmax?").font(.body)
                    }
                }
                Card {
                    PikoSays(text: "Priya's question matches yours. Want me to draft a 3-sentence answer you can add to the shared note?", mood: .listening)
                }
            }
        }
    }

    private func obsidian(_ p: Paper) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: Binding(get: { p.sharedToVault }, set: { life.setShared(p.id, $0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Share to Research vault").font(.headline)
                            Text("Priya and Marco can see highlights and the summary.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tint(Color(hex: 0x7C5CE0))
                    Divider()
                    Label(p.noteFile, systemImage: "doc.text").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }

            Card(padding: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(markdown(p))
                        .font(.system(.caption, design: .monospaced))
                        .padding(16)
                        .textSelection(.enabled)
                }
                .background(Color(hex: 0x1E1E2A))
                .foregroundStyle(Color(hex: 0xDCD7F5))
                .clipShape(.rect(cornerRadius: 24))
            }

            Text("Piko only edits the sections between its markers. Your notes and your group's notes are never rewritten.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20)
        }
    }

    private func markdown(_ p: Paper) -> String {
        let hl = p.highlights.map { "> \($0.text.prefix(48))… — p.\($0.page) (\($0.by.name))" }.joined(separator: "\n")
        return """
        ---
        title: \(p.title)
        year: \(p.year)
        arxiv: \(p.arxiv)
        status: \(p.shelf.rawValue.lowercased())
        progress: \(String(format: "%.2f", p.progress))
        tags: [\(p.tags.joined(separator: ", "))]
        ---
        ## Summary
        <!-- piko:start summary -->
        \(p.tldr.first.map { $0.replacingOccurrences(of: "**", with: "") } ?? "")
        <!-- piko:end -->

        ## Highlights
        <!-- piko:start highlights -->
        \(hl.isEmpty ? "(none yet)" : hl)
        <!-- piko:end -->

        ## My notes
        \(p.myNotes.isEmpty ? "…" : p.myNotes)

        ## Related
        [[devlin2019-bert]] · [[shaw2018-relative]]
        """
    }
}
