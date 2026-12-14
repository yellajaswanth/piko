import Foundation

/// Reads the recent daily notes on the phone (no Claude call) and pulls out what's still open,
/// what's coming up, where attention went, and the decisions made.
///
/// It relies on the shape Piko writes: `##` theme sections, `[09:30]` times, `- [ ]` tasks,
/// and decisions starting with "Decided:".
@Observable
final class ThreadsStore {
    struct Item: Identifiable, Hashable {
        enum Task { case open, done }
        var id: String { path + "#" + String(line) }
        var day: Date
        var path: String
        var line: Int
        var raw: String          // the line exactly as in the note
        var theme: String
        var text: String         // without checkbox and time
        var time: String?        // "09:30"
        var task: Task?
        var topLevel: Bool
        var isDecision: Bool
        var mentions: [Date]     // dates written in the item, e.g. 2026-12-18
    }

    struct Theme: Hashable {
        var key: String          // lowercased name, the identity across days
        var name: String         // as written most recently
    }

    private(set) var items: [Item] = []
    private(set) var isLoading = false
    private(set) var notesRead = 0
    /// Notes in the window that are still only in iCloud and couldn't be read.
    private(set) var notesMissing = 0
    var problem: String?

    /// How far back to look.
    static let days = 45

    // MARK: - Loading

    func load(from vault: Vault) async {
        isLoading = true
        defer { isLoading = false }
        vault.refreshDailyNotes()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var found: [Item] = []
        var read = 0, missing = 0
        for back in 0..<Self.days {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let path = vault.dailyPath(for: day)
            guard vault.exists(path) else { continue }
            try? await vault.prepare([path], timeout: .seconds(8))
            guard let doc = vault.read(path) else { missing += 1; continue }
            read += 1
            found += Self.parse(doc, day: day, path: path)
        }
        items = found
        notesRead = read
        notesMissing = missing
    }

    static func parse(_ doc: String, day: Date, path: String) -> [Item] {
        var items: [Item] = []
        var theme = "Unsorted"
        var skipping = false
        let lines = Vault.splitFrontmatter(doc).body.components(separatedBy: "\n")
        let offset = doc.components(separatedBy: "\n").count - lines.count
        for (index, line) in lines.enumerated() {
            if line.hasPrefix("## ") {
                theme = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                skipping = theme.lowercased() == "at a glance"
                continue
            }
            if line.hasPrefix("# ") || skipping { continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") else { continue }
            var rest = Substring(trimmed.dropFirst(2))
            var task: Item.Task?
            if rest.lowercased().hasPrefix("[ ] ") { task = .open; rest = rest.dropFirst(4) }
            else if rest.lowercased().hasPrefix("[x] ") { task = .done; rest = rest.dropFirst(4) }
            var time: String?
            if let m = rest.prefixMatch(of: /\[(\d{1,2}:\d{2})\]\s*/) {
                time = String(m.output.1)
                rest = rest[m.range.upperBound...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            let lower = text.lowercased()
            items.append(Item(
                day: day, path: path, line: index + offset, raw: line, theme: theme, text: text, time: time,
                task: task, topLevel: !line.hasPrefix(" ") && !line.hasPrefix("\t"),
                isDecision: lower.hasPrefix("decided") || lower.hasPrefix("decision:") || lower.contains(" decided to "),
                mentions: text.matches(of: /\d{4}-\d{2}-\d{2}/).compactMap { AppleOrganizer.parse(String($0.output))?.date }))
        }
        return items
    }

    // MARK: - Views of the data

    /// Unticked tasks, grouped by theme, oldest first within each.
    var openLoops: [(theme: Theme, items: [Item])] {
        let open = items.filter { $0.task == .open }
        return group(open).map { ($0.theme, $0.items.sorted { ($0.day, $0.time ?? "") < ($1.day, $1.time ?? "") }) }
            .sorted { ($0.items.first?.day ?? .now) < ($1.items.first?.day ?? .now) }
    }

    var openCount: Int { items.filter { $0.task == .open }.count }

    var oldestOpenDays: Int? {
        items.filter { $0.task == .open }.map(\.day).min().map(Self.age)
    }

    /// Items that mention a date from today on (not done), soonest first, one row per item.
    var comingUp: [(date: Date, item: Item)] {
        let today = Calendar.current.startOfDay(for: .now)
        let limit = Calendar.current.date(byAdding: .day, value: 90, to: today)!
        var seen = Set<String>()
        return items.filter { $0.task != .done }
            .compactMap { item in item.mentions.filter { $0 >= today && $0 <= limit }.min().map { ($0, item) } }
            .sorted { $0.0 < $1.0 }
            .filter { seen.insert($0.1.text.lowercased()).inserted }
    }

    /// Decisions, newest first.
    var decisions: [Item] {
        items.filter(\.isDecision).sorted { ($0.day, $0.time ?? "") > ($1.day, $1.time ?? "") }
    }

    var decisionsThisWeek: Int {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now))!
        return decisions.filter { $0.day >= start }.count
    }

    /// The five themes with the most items over the last `days` days; the rest count as "Other".
    func topThemes(days: Int = 14) -> [Theme] {
        let counted = group(recent(days))
        return counted.sorted { $0.items.count > $1.items.count }.prefix(5).map(\.theme)
    }

    struct AttentionRow: Identifiable, Hashable {
        var day: Date
        var theme: String
        var count: Int
        var id: String { "\(day.timeIntervalSince1970)|\(theme)" }
    }

    /// Top-level items per day and theme over the last `days` days (zero days included).
    func attention(days: Int = 14) -> [AttentionRow] {
        let top = topThemes(days: days)
        let keys = Set(top.map(\.key))
        let calendar = Calendar.current
        var rows: [AttentionRow] = []
        let recentItems = recent(days)
        for back in (0..<days).reversed() {
            let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: .now))!
            let ofDay = recentItems.filter { calendar.isDate($0.day, inSameDayAs: day) }
            for theme in top {
                rows.append(AttentionRow(day: day, theme: theme.name, count: ofDay.filter { $0.theme.lowercased() == theme.key }.count))
            }
            rows.append(AttentionRow(day: day, theme: "Other", count: ofDay.filter { !keys.contains($0.theme.lowercased()) }.count))
        }
        return rows
    }

    /// Items by hour of the day they were dumped, over the last `days` days.
    func byHour(days: Int = 14) -> [(hour: Int, count: Int)] {
        let hours = recent(days).compactMap { $0.time.flatMap { Int($0.prefix { $0 != ":" }) } }
        return (0..<24).map { h in (h, hours.filter { $0 == h }.count) }
    }

    func count(of theme: String, days: Int = 14) -> Int {
        theme == "Other"
            ? recent(days).count - topThemes(days: days).map { t in recent(days).filter { $0.theme.lowercased() == t.key }.count }.reduce(0, +)
            : recent(days).filter { $0.theme.lowercased() == theme.lowercased() }.count
    }

    private func recent(_ days: Int) -> [Item] {
        let start = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now))!
        return items.filter { $0.topLevel && $0.day >= start }
    }

    private func group(_ items: [Item]) -> [(theme: Theme, items: [Item])] {
        var byKey: [String: [Item]] = [:]
        for item in items { byKey[item.theme.lowercased(), default: []].append(item) }
        return byKey.map { key, items in
            let newest = items.max { $0.day < $1.day }!
            return (Theme(key: key, name: newest.theme), items)
        }
    }

    static func age(_ day: Date) -> Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: day), to: Calendar.current.startOfDay(for: .now)).day ?? 0
    }

    // MARK: - Ticking

    /// Ticks a task off (or back on) in its original note, then updates the list.
    func setDone(_ item: Item, _ done: Bool, in vault: Vault) async {
        do {
            try await vault.prepare([item.path])
            let updated = try vault.setTask(item.raw, done: done, in: item.path)
            if let i = items.firstIndex(where: { $0.id == item.id }) {
                items[i].task = done ? .done : .open
                items[i].raw = updated
            }
        } catch {
            problem = error.localizedDescription
        }
    }
}
