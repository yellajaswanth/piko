import SwiftUI

/// Papers you're reading, the notes your group shares in Obsidian, and Piko's summaries.
struct LibraryView: View {
    @Environment(LifeStore.self) private var life
    @State private var shelf: Paper.Shelf = .reading
    @State private var showSync = false
    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(eyebrow: "\(life.readingStreak)-day streak 🔥", title: "Library") {
                        Button { showAdd = true } label: {
                            Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
                        }
                        .buttonStyle(.glass).buttonBorderShape(.circle).tint(.primary)
                        .accessibilityLabel("Add paper")
                    }

                    Button { showSync = true } label: { VaultCard() }.buttonStyle(.plain)

                    Picker("Shelf", selection: $shelf) {
                        ForEach(Paper.Shelf.allCases) { s in
                            Text("\(s.rawValue) \(life.papers.filter { $0.shelf == s }.count)").tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    VStack(spacing: 12) {
                        ForEach(life.papers.filter { $0.shelf == shelf }) { p in
                            NavigationLink { PaperDetailView(paperID: p.id) } label: { PaperRow(paper: p) }
                                .buttonStyle(.plain)
                        }
                    }
                    .animation(.snappy, value: shelf)

                    SectionTitle(title: "Summaries")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(life.summaries) { s in SummaryCard(summary: s) }
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollClipDisabled()
                }
                .padding(.bottom, 24)
            }
            .background(PageBackground(tint: Domain.learn.color))
            .toolbarVisibility(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSync) { ObsidianSyncView().presentationDetents([.large]) }
            .sheet(isPresented: $showAdd) { AddPaperSheet().presentationDetents([.medium]) }
        }
    }
}

// MARK: - Pieces

struct VaultCard: View {
    @Environment(LifeStore.self) private var life

    var body: some View {
        Card {
            HStack(spacing: 12) {
                IconTile(symbol: "diamond.fill", color: Color(hex: 0x7C5CE0), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Obsidian · Research").font(.headline)
                    HStack(spacing: 4) {
                        Circle().fill(.green).frame(width: 7, height: 7)
                        Text("Synced 2 min ago · 3 new notes").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                HStack(spacing: -8) {
                    ForEach(life.collaborators) { Avatar(person: $0, size: 28) }
                }
            }
        }
    }
}

struct Avatar: View {
    var person: Collaborator
    var size: CGFloat = 28

    var body: some View {
        Text(person.initials)
            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(person.color.gradient, in: .circle)
            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2))
            .accessibilityLabel(person.name)
    }
}

struct PaperCover: View {
    var paper: Paper
    var width: CGFloat = 64

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [paper.cover.0, paper.cover.1], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(paper.venue.uppercased()).font(.system(size: width * 0.12, weight: .heavy))
                Text(String(paper.year)).font(.system(size: width * 0.2, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(width * 0.1)
        }
        .frame(width: width, height: width * 1.3)
        .clipShape(.rect(cornerRadius: width * 0.14))
        .shadow(color: paper.cover.1.opacity(0.35), radius: 6, y: 3)
    }
}

struct PaperRow: View {
    var paper: Paper

    var body: some View {
        Card(padding: 14) {
            HStack(alignment: .top, spacing: 14) {
                PaperCover(paper: paper)
                VStack(alignment: .leading, spacing: 6) {
                    Text(paper.title).font(.headline).lineLimit(2)
                    Text(paper.authors).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if paper.shelf == .reading {
                        ProgressView(value: paper.progress).tint(Domain.learn.color)
                        HStack {
                            Text("p. \(paper.page) of \(paper.pages) · \(paper.minutesLeft) min left")
                            Spacer()
                            if !paper.highlights.isEmpty {
                                Label("\(paper.highlights.count)", systemImage: "highlighter")
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(paper.lastRead).font(.caption).foregroundStyle(.secondary)
                        HStack { ForEach(paper.tags, id: \.self) { Chip(text: $0, color: Domain.learn.color) } }
                    }
                }
            }
        }
    }
}

struct SummaryCard: View {
    var summary: DigestSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                IconTile(symbol: summary.symbol, color: summary.color, size: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(summary.title).font(.headline)
                    Text(summary.period).font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(summary.bullets, id: \.self) { b in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(summary.color).frame(width: 5, height: 5)
                        Text(b).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 260, height: 220, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
    }
}

struct AddPaperSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var link = "https://arxiv.org/abs/2005.14165"

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextField("arXiv link, DOI, or title", text: $link)
                    .textFieldStyle(.plain)
                    .padding(14)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
                Card(padding: 14) {
                    HStack(spacing: 12) {
                        PaperCover(paper: Paper(title: "Language Models are Few-Shot Learners", authors: "Brown et al.", venue: "NeurIPS", year: 2020,
                                                arxiv: "2005.14165", shelf: .toRead, page: 0, pages: 75, lastRead: "", tldr: [], highlights: [],
                                                myNotes: "", tags: [], cover: (Color(hex: 0x30C26B), Color(hex: 0x4F8DF3))), width: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Language Models are Few-Shot Learners").font(.subheadline.weight(.semibold))
                            Text("Brown et al. · NeurIPS 2020 · 75 pages").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, -16)
                PrivacyNote(tier: .public, text: "Only the link is looked up — it's a public paper")
                Spacer()
                Button { dismiss() } label: { Text("Add to To read").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).tint(Domain.learn.color).controlSize(.large)
            }
            .padding(20)
            .navigationTitle("Add a paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } } }
        }
    }
}
