import Charts
import SwiftUI

/// Everything still open across your days, what's coming up, where your attention went,
/// and the decisions you made, read from your recent daily notes on the phone.
struct ThreadsView: View {
    @Environment(NotesStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var threads = ThreadsStore()

    var body: some View {
        List {
            if threads.items.isEmpty && !threads.isLoading {
                ContentUnavailableView("Nothing here yet", systemImage: "square.stack.3d.up",
                                       description: Text("Threads fill in from your daily notes as you dump. Open tasks, dates and decisions show up here."))
            } else {
                Section { summary }
                openLoops
                comingUp
                attention
                decisions
                Section {
                } footer: {
                    Text("From the last \(ThreadsStore.days) days of daily notes (\(threads.notesRead) read\(threads.notesMissing > 0 ? ", \(threads.notesMissing) still in iCloud" : "")). Read on this iPhone; nothing is sent anywhere.")
                }
            }
        }
        .navigationTitle("Threads")
        .overlay { if threads.isLoading && threads.items.isEmpty { ProgressView() } }
        .refreshable { await threads.load(from: store.vault) }
        .task { await threads.load(from: store.vault) }
        .alert("Couldn't update the note", isPresented: Binding(get: { threads.problem != nil }, set: { if !$0 { threads.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(threads.problem ?? "") }
    }

    // MARK: - Summary

    private var summary: some View {
        HStack(spacing: 0) {
            stat("\(threads.openCount)", "open tasks")
            Divider()
            stat(threads.oldestOpenDays.map { $0 == 0 ? "today" : "\($0)d" } ?? "–", "oldest open")
            Divider()
            stat("\(threads.decisionsThisWeek)", "decisions this week")
        }
        .padding(.vertical, 4)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Open loops

    @ViewBuilder
    private var openLoops: some View {
        let groups = threads.openLoops
        if !groups.isEmpty {
            Section {
                ForEach(groups, id: \.theme) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.theme.name).font(.subheadline.weight(.semibold))
                        ForEach(group.items) { item in taskRow(item) }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Open loops")
            } footer: {
                Text("Tap the circle to tick a task off; Piko marks it done in its note. Tap the text to open that day in Obsidian.")
            }
        }
    }

    private func taskRow(_ item: ThreadsStore.Item) -> some View {
        let done = item.task == .done
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                Task { await threads.setDone(item, !done, in: store.vault) }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? Theme.amber : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 2) {
                Text(item.text).font(.callout)
                    .strikethrough(done).foregroundStyle(done ? .secondary : .primary)
                Text(ageLabel(item)).font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
            .onTapGesture { open(item) }
        }
    }

    private func ageLabel(_ item: ThreadsStore.Item) -> String {
        let age = ThreadsStore.age(item.day)
        let when = age == 0 ? "today" : age == 1 ? "yesterday" : "\(age) days ago"
        return "Added \(when)" + (item.time.map { " at \($0)" } ?? "")
    }

    // MARK: - Coming up

    @ViewBuilder
    private var comingUp: some View {
        let upcoming = threads.comingUp
        if !upcoming.isEmpty {
            Section("Coming up") {
                ForEach(upcoming, id: \.item.id) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(spacing: 0) {
                            Text(row.date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            Text(row.date.formatted(.dateTime.day())).font(.title3.weight(.bold)).monospacedDigit()
                        }
                        .frame(width: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.item.text).font(.callout)
                            Text(row.item.theme + " · " + relative(row.date)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                    .onTapGesture { open(row.item) }
                }
            }
        }
    }

    private func relative(_ date: Date) -> String {
        let days = -ThreadsStore.age(date)
        return days == 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days"
    }

    // MARK: - Attention

    @ViewBuilder
    private var attention: some View {
        let rows = threads.attention()
        let total = rows.map(\.count).reduce(0, +)
        if total > 0 {
            let themes = threads.topThemes().map(\.name) + ["Other"]
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Items per day by theme, last 14 days").font(.subheadline.weight(.semibold))
                    Chart(rows.filter { $0.count > 0 }) { row in
                        BarMark(x: .value("Day", row.day, unit: .day), y: .value("Items", row.count))
                            .foregroundStyle(by: .value("Theme", row.theme))
                            .clipShape(.rect(cornerRadius: 2))
                    }
                    .chartForegroundStyleScale(domain: themes, range: themes.indices.map(Self.color))
                    .chartLegend(.hidden)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: 3)) {
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { AxisGridLine().foregroundStyle(Color.gray.opacity(0.25)); AxisValueLabel() }
                    }
                    .frame(height: 180)
                    .accessibilityLabel("Items per day by theme over the last 14 days")

                    // Text legend with counts: identity never rests on color alone.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(Array(themes.enumerated()), id: \.offset) { i, theme in
                            let count = threads.count(of: theme)
                            if count > 0 {
                                HStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 2).fill(Self.color(i)).frame(width: 10, height: 10)
                                    Text(theme).font(.caption).lineLimit(1)
                                    Text("\(count)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)

                hourChart
            } header: {
                Text("Where your attention went")
            }
        }
    }

    @ViewBuilder
    private var hourChart: some View {
        let hours = threads.byHour()
        if hours.contains(where: { $0.count > 0 }) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Items by time of day, last 14 days").font(.subheadline.weight(.semibold))
                Chart(hours, id: \.hour) { row in
                    BarMark(x: .value("Hour", row.hour), y: .value("Items", row.count), width: .fixed(9))
                        .foregroundStyle(Self.color(0))
                        .clipShape(.rect(cornerRadius: 2))
                }
                .chartXScale(domain: -0.5...23.5)
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                        AxisValueLabel { if let h = value.as(Int.self) { Text(h == 0 ? "12a" : h == 12 ? "12p" : h < 12 ? "\(h)a" : "\(h - 12)p") } }
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) { AxisGridLine().foregroundStyle(Color.gray.opacity(0.25)); AxisValueLabel() } }
                .frame(height: 120)
                .accessibilityLabel("Items by hour of the day over the last 14 days")
            }
            .padding(.vertical, 6)
        }
    }

    /// The validated categorical palette, slots 1–5 in fixed order (light and dark steps),
    /// and a neutral gray for "Other".
    static func color(_ slot: Int) -> Color {
        let pairs: [(UInt32, UInt32)] = [(0x257de0, 0x338ced), (0xf47230, 0xe76624), (0x00b894, 0x00a888),
                                         (0xf2a600, 0xd28e05), (0xee7fac, 0xe24d8b), (0x9a9a9a, 0x6e6e6e)]
        let (light, dark) = pairs[min(slot, pairs.count - 1)]
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    // MARK: - Decisions

    @ViewBuilder
    private var decisions: some View {
        let list = threads.decisions
        if !list.isEmpty {
            Section("Decisions") {
                ForEach(list) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.text.replacing(/^(?i)decided:\s*/, with: "")).font(.callout)
                        Text(item.theme + " · " + item.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                    .onTapGesture { open(item) }
                }
            }
        }
    }

    // MARK: - Helpers

    private func open(_ item: ThreadsStore.Item) {
        guard store.vault.isPicked else { return }
        var c = URLComponents(string: "obsidian://open")!
        c.queryItems = [.init(name: "vault", value: store.vault.root.lastPathComponent), .init(name: "file", value: item.path)]
        if let url = c.url { openURL(url) }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}
