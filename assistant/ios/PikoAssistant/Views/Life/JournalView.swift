import SwiftUI

/// Emotional journal. The most private thing in the app: on-device only, always.
struct JournalView: View {
    @Environment(LifeStore.self) private var life
    @State private var draft = ""
    @FocusState private var writing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(life.todayMood == nil ? "How are you, really?" : "Today: \(life.todayMood!.emoji) \(life.todayMood!.label)")
                            .font(.headline)
                        HStack {
                            ForEach(Mood.allCases) { m in
                                Button { life.logMood(m) } label: {
                                    Text(m.emoji)
                                        .font(.system(size: 30))
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .background(life.todayMood == m ? m.color.opacity(0.25) : .clear, in: .rect(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(m.label)
                            }
                        }
                        TextField("What's on your mind?", text: $draft, axis: .vertical)
                            .lineLimit(3...8)
                            .focused($writing)
                            .padding(12)
                            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
                        HStack {
                            PrivacyNote(tier: .private, text: "Never leaves this iPhone")
                            Spacer()
                            Button("Save") { life.saveEntry(draft); draft = ""; writing = false }
                                .buttonStyle(.glassProminent)
                                .tint(Domain.mind.color)
                                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }

                SectionTitle(title: "Last 5 weeks")
                Card { MoodGrid(history: life.moodHistory) }

                SectionTitle(title: "Piko noticed")
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        PikoSays(text: "You've felt **good or great on 4 of 5 gym days** this month — and lower after short sleep.", mood: .happy)
                        Divider()
                        PikoSays(text: "Your reading-group days come with your **longest entries**. Something there energizes you.", mood: .idle)
                        Text("Patterns found on-device by Apple's model. Piko never sends journal text to the cloud.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                SectionTitle(title: "Entries")
                ForEach(life.journal) { e in
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(e.mood.emoji).font(.title2)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(e.date.shortDay).font(.subheadline.weight(.semibold))
                                    Text(e.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Chip(text: e.mood.label, color: e.mood.color)
                            }
                            Text(e.text).font(.body)
                            if !e.tags.isEmpty {
                                HStack { ForEach(e.tags, id: \.self) { Chip(text: "#\($0)") } }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .background(PageBackground(tint: Domain.mind.color))
        .navigationTitle("Journal")
        .toolbarVisibility(.hidden, for: .tabBar)
        .scrollDismissesKeyboard(.interactively)
    }
}

/// GitHub-style grid of daily moods, 7 rows (weekdays) × 5 columns (weeks).
struct MoodGrid: View {
    var history: [Mood?]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let weeks = stride(from: 0, to: history.count, by: 7).map { Array(history[$0..<min($0 + 7, history.count)]) }
            HStack(spacing: 6) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: 6) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, m in
                            RoundedRectangle(cornerRadius: 6)
                                .fill(m?.color ?? Color(.tertiarySystemFill))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                ForEach(Mood.allCases) { m in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3).fill(m.color).frame(width: 10, height: 10)
                        Text(m.label).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
