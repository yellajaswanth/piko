import Foundation

/// The Obsidian vault Piko writes into: a folder the user picks once (usually
/// iCloud Drive › Obsidian › <vault>). Until one is picked, notes go to
/// "Piko Notes" in the app's own folder, visible in the Files app.
///
/// Piko follows the vault as it already is: dumps go into today's daily note in the
/// folder where the vault keeps its `YYYY-MM-DD.md` notes, created from the vault's own
/// daily template. Piko keeps none of its own files in the vault.
@Observable
final class Vault {
    private(set) var root: URL
    private(set) var isPicked = false
    @ObservationIgnored private var dailyCache: DailyNotes?

    private static let bookmarkKey = "vaultBookmark"

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appending(path: "Piko Notes", directoryHint: .isDirectory)
        if let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale),
               url.startAccessingSecurityScopedResource() {
                root = url
                isPicked = true
                if stale { remember(url) }
            }
        }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    var name: String { isPicked ? root.lastPathComponent : "Piko Notes (on this iPhone)" }

    /// Called with the folder the user picked in the system folder picker.
    func use(_ url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        if isPicked { root.stopAccessingSecurityScopedResource() }
        root = url
        isPicked = true
        dailyCache = nil
        remember(url)
    }

    private func remember(_ url: URL) {
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        }
    }

    // MARK: - Daily notes

    struct DailyNotes: Equatable {
        var folder: String      // e.g. "_inbox" ("" for the vault root)
        var template: String?   // e.g. "_inbox/_templates/daily.md"
    }

    /// Where daily notes live. Obsidian's own Daily Notes folder setting wins; otherwise
    /// it's the folder that already holds the most `YYYY-MM-DD.md` notes.
    var dailyNotes: DailyNotes {
        if let dailyCache { return dailyCache }
        let config = obsidianDailyConfig()
        let folder = config.folder ?? mostDatedFolder() ?? "Inbox"
        let found = DailyNotes(folder: folder, template: config.template)
        dailyCache = found
        return found
    }

    /// Looks for the daily-notes folder again next time (the vault may have changed).
    func refreshDailyNotes() { dailyCache = nil }

    func dailyPath(for date: Date = .now) -> String {
        let name = Self.dayString(date) + ".md"
        let folder = dailyNotes.folder
        return folder.isEmpty ? name : folder + "/" + name
    }

    /// What a brand-new daily note starts as: the vault's daily template with its date filled
    /// in, or just a `# YYYY-MM-DD` title if there's no template. Call `prepare` on the
    /// template first if it may be in iCloud.
    func newDailyNote(for date: Date = .now) -> String {
        guard let path = dailyNotes.template, let template = read(path) else { return "# \(Self.dayString(date))\n" }
        return Self.fillTemplate(template, date: date)
    }

    private func obsidianDailyConfig() -> (folder: String?, template: String?) {
        let url = root.appending(path: ".obsidian/daily-notes.json")
        guard Self.isLocal(url), let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (nil, nil) }
        func clean(_ s: String?) -> String? {
            guard var s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            while s.hasPrefix("/") { s.removeFirst() }
            while s.hasSuffix("/") { s.removeLast() }
            return s.isEmpty ? nil : s
        }
        var template = clean(json["template"] as? String)
        if let t = template, !t.lowercased().hasSuffix(".md") { template = t + ".md" }
        return (clean(json["folder"] as? String), template)
    }

    private func mostDatedFolder() -> String? {
        var counts: [String: Int] = [:]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil,
                                                          options: [.skipsPackageDescendants]) else { return nil }
        for case let url as URL in walker {
            var name = url.lastPathComponent
            if let cloud = Self.placeholderName(name) { name = cloud }
            else if name.hasPrefix(".") || Self.isTemplateFolder(name) { walker.skipDescendants(); continue }
            if walker.level > 4 { walker.skipDescendants(); continue }
            guard Self.isDayNoteName(name) else { continue }
            var parts = relative(url).split(separator: "/").map(String.init)
            parts.removeLast()
            counts[parts.joined(separator: "/"), default: 0] += 1
        }
        // Most daily notes wins; on a tie, the shallower folder.
        return counts.max { a, b in a.value != b.value ? a.value < b.value : a.key.count > b.key.count }?.key
    }

    static func dayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private static func isDayNoteName(_ name: String) -> Bool {
        name.wholeMatch(of: /\d{4}-\d{2}-\d{2}\.md/) != nil
    }

    private static func isTemplateFolder(_ name: String) -> Bool {
        ["templates", "_templates", "template"].contains(name.lowercased())
    }

    /// Fills Obsidian's `{{date}}`, `{{date:FORMAT}}`, `{{title}}` and `{{time}}` placeholders.
    static func fillTemplate(_ template: String, date: Date) -> String {
        let posix = Locale(identifier: "en_US_POSIX")
        func format(_ moment: String) -> String {
            // The common Moment.js tokens, mapped to Foundation's.
            var f = moment
            for (a, b) in [("YYYY", "yyyy"), ("YY", "yy"), ("dddd", "EEEE"), ("ddd", "EEE"), ("DD", "dd"), ("Do", "d"), ("D", "d")] {
                f = f.replacingOccurrences(of: a, with: b)
            }
            let df = DateFormatter(); df.locale = posix; df.dateFormat = f
            return df.string(from: date)
        }
        var out = template
        for match in template.matches(of: /\{\{date:([^}]+)\}\}/) {
            out = out.replacingOccurrences(of: String(match.output.0), with: format(String(match.output.1)))
        }
        for match in template.matches(of: /\{\{time:([^}]+)\}\}/) {
            out = out.replacingOccurrences(of: String(match.output.0), with: format(String(match.output.1)))
        }
        out = out.replacingOccurrences(of: "{{date}}", with: dayString(date))
            .replacingOccurrences(of: "{{title}}", with: dayString(date))
            .replacingOccurrences(of: "{{time}}", with: format("HH:mm"))
        return out
    }

    // MARK: - Reading

    /// Every note's path and its headings, so the model can see how the vault is organized
    /// and which notes and sections already exist. Notes still in iCloud are listed by path
    /// only. Skips Obsidian's own folders and templates, and caps the size of the prompt.
    func map(limit: Int = 400) -> String {
        var lines: [String] = []
        var notes = 0
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsPackageDescendants]) else { return "" }
        for case let url as URL in walker {
            let name = url.lastPathComponent
            if let cloudName = Self.placeholderName(name) {
                // ".Groceries.md.icloud" stands for "Groceries.md", which lives only in iCloud.
                var parts = relative(url).split(separator: "/").map(String.init)
                parts[parts.count - 1] = cloudName
                if cloudName.lowercased().hasSuffix(".md") { lines.append(parts.joined(separator: "/")); notes += 1 }
                continue
            }
            if name.hasPrefix(".") || Self.isTemplateFolder(name) { walker.skipDescendants(); continue }
            guard url.pathExtension.lowercased() == "md" else { continue }
            let headings = (Self.isLocal(url) ? try? String(contentsOf: url, encoding: .utf8) : nil)
                .map(Self.headings) ?? []
            lines.append(relative(url))
            lines.append(contentsOf: headings.prefix(20).map { "  " + $0 })
            notes += 1
            if notes >= limit { lines.append("… (more notes not listed)"); break }
        }
        return lines.joined(separator: "\n")
    }

    /// Note and folder names, cleaned up ("2025-04-20-immigration-planning.md" → "immigration planning"),
    /// as words for dictation to expect. Most recently changed first.
    func vocabulary(limit: Int = 200) -> [String] {
        var found: [(String, Date)] = []
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey],
                                                          options: [.skipsPackageDescendants]) else { return [] }
        for case let url as URL in walker {
            var name = url.lastPathComponent
            if let cloud = Self.placeholderName(name) { name = cloud }
            else if name.hasPrefix(".") || Self.isTemplateFolder(name) { walker.skipDescendants(); continue }
            let isNote = name.lowercased().hasSuffix(".md")
            if isNote { name = String(name.dropLast(3)) } else if url.pathExtension != "" { continue }
            name = name.replacing(/^\d{4}-\d{2}-\d{2}[-_ ;]*/, with: "")
                .replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespaces)
            guard name.count > 2, name.rangeOfCharacter(from: .letters) != nil, !name.hasPrefix("Untitled") else { continue }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            found.append((name, date))
        }
        var seen = Set<String>()
        return found.sorted { $0.1 > $1.1 }.map(\.0).filter { seen.insert($0.lowercased()).inserted }.prefix(limit).map { $0 }
    }

    static func headings(_ doc: String) -> [String] {
        doc.split(separator: "\n").map(String.init).filter { $0.hasPrefix("#") && $0.contains(" ") }
    }

    /// The note's text, or nil if it doesn't exist. Call `prepare` first for notes that may be in iCloud.
    func read(_ path: String) -> String? {
        guard let url = url(for: path), FileManager.default.fileExists(atPath: url.path) else { return nil }
        var text: String?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { u in
            text = try? String(contentsOf: u, encoding: .utf8)
        }
        return text
    }

    /// True if a note exists at this path, on the phone or only in iCloud.
    func exists(_ path: String) -> Bool {
        guard let url = url(for: path) else { return false }
        return FileManager.default.fileExists(atPath: url.path) || hasCloudOnlyCopy(url)
    }

    /// Same note? Compares resolved paths, ignoring case and a missing ".md".
    func same(_ a: String, _ b: String) -> Bool {
        guard let x = url(for: a), let y = url(for: b) else { return false }
        return Self.canonical(x).caseInsensitiveCompare(Self.canonical(y)) == .orderedSame
    }

    func isTemplate(_ path: String) -> Bool {
        path.split(separator: "/").dropLast().contains { Self.isTemplateFolder(String($0)) }
            || dailyNotes.template.map { same($0, path) } == true
    }

    // MARK: - Writing

    /// Adds `text` under the heading `section` in the note at `path`, creating the section if
    /// needed. A missing note starts as `newNote` (or a plain title). Returns true if it created
    /// the note. Call `prepare` first so iCloud notes are on the phone.
    @discardableResult
    func append(_ text: String, to path: String, section: String, newNote: String? = nil) throws -> Bool {
        guard let url = url(for: path) else { throw VaultError.badPath(path) }
        var created = false
        try update(url, path: path) { existing in
            created = existing == nil
            let doc = existing ?? newNote ?? "# \(url.deletingPathExtension().lastPathComponent)\n"
            return Self.insert(text.trimmingCharacters(in: .whitespacesAndNewlines), under: section, in: doc)
        }
        return created
    }

    /// Replaces a note only if it still reads `expected`, so edits made meanwhile (in Obsidian,
    /// or another dump) are never overwritten.
    func replace(_ path: String, with text: String, ifStill expected: String) throws {
        guard let url = url(for: path) else { throw VaultError.badPath(path) }
        var changed = false
        try update(url, path: path) { current in
            guard current == expected else { changed = true; return current ?? "" }
            return text
        }
        if changed { throw VaultError.changed(path) }
    }

    /// Ticks the task on `line` (matched exactly) on or off. Returns the line as it now reads.
    /// Throws `.changed` if the line isn't in the note any more (edited meanwhile).
    @discardableResult
    func setTask(_ line: String, done: Bool, in path: String) throws -> String {
        guard let url = url(for: path) else { throw VaultError.badPath(path) }
        var updated: String?
        try update(url, path: path) { current in
            var lines = (current ?? "").components(separatedBy: "\n")
            guard let i = lines.firstIndex(of: line) else { return current ?? "" }
            let (from, to) = done ? ("- [ ] ", "- [x] ") : ("- [x] ", "- [ ] ")
            guard let r = lines[i].range(of: from) ?? (done ? nil : lines[i].range(of: "- [X] ")) else { return current ?? "" }
            lines[i].replaceSubrange(r, with: to)
            updated = lines[i]
            return lines.joined(separator: "\n")
        }
        guard let updated else { throw VaultError.changed(path) }
        return updated
    }

    // MARK: - Time stamps and tidying

    /// Puts "[09:30] " at the start of each top-level item (after the checkbox for tasks).
    /// Nested lines and items that already have a time are left alone.
    static func stamp(_ text: String, time: String) -> String {
        let hasTime = { (s: Substring) in s.prefixMatch(of: /\[\d{1,2}:\d{2}\]/) != nil }
        return text.components(separatedBy: "\n").map { line in
            guard let first = line.first, !" \t#|>".contains(first), !line.hasPrefix("```"), !line.hasPrefix("---")
            else { return line }
            for prefix in ["- [ ] ", "- [x] ", "- [X] ", "- ", "* "] where line.hasPrefix(prefix) {
                let rest = line.dropFirst(prefix.count)
                return hasTime(rest) ? line : prefix + "[\(time)] " + rest
            }
            return hasTime(Substring(line)) ? line : "[\(time)] " + line
        }.joined(separator: "\n")
    }

    static func timeString(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// Splits off YAML frontmatter ("---" … "---") so it can be kept exactly as it is.
    static func splitFrontmatter(_ doc: String) -> (frontmatter: String, body: String) {
        guard doc.hasPrefix("---\n"), let end = doc.range(of: "\n---\n", range: doc.index(doc.startIndex, offsetBy: 4)..<doc.endIndex)
        else { return ("", doc) }
        return (String(doc[..<end.upperBound]), String(doc[end.upperBound...]))
    }

    /// Why a rewritten note can't be trusted, or nil if everything in the original is either still
    /// there or listed in `removed`: tasks (open and done), time stamps, links, embeds, URLs and tags.
    /// `asked`: they asked for a specific change, which may tick tasks off.
    static func tidyProblem(original: String, rewritten: String, removed: [String] = [], asked: Bool = false) -> String? {
        let gone = removed.joined(separator: "\n")
        func tasks(_ s: String, done: Bool) -> Int {
            s.components(separatedBy: "\n").filter {
                let t = $0.trimmingCharacters(in: .whitespaces).lowercased()
                return t.hasPrefix(done ? "- [x]" : "- [ ]")
            }.count
        }
        let openLost = tasks(original, done: false) - tasks(rewritten, done: false)
        let doneLost = tasks(original, done: true) - tasks(rewritten, done: true)
        let ticked = asked ? max(0, -doneLost) : 0   // open tasks they asked to mark done
        if doneLost < 0, !asked { return "it would have changed which tasks are done" }
        if doneLost > tasks(gone, done: true) { return "it would have dropped a done task without saying so" }
        if openLost > tasks(gone, done: false) + ticked { return "it would have dropped a task without saying so" }
        func all(_ s: String, _ pattern: Regex<Substring>) -> [String] {
            s.matches(of: pattern).filter { m in
                // A "#tag" only counts at the start of a line or after a space (not "C#" or "page#part").
                guard s[m.range].first == "#", m.range.lowerBound > s.startIndex else { return true }
                return s[s.index(before: m.range.lowerBound)].isWhitespace
            }.map { String($0.output) }
        }
        let patterns: [Regex<Substring>] = [/\[\d{1,2}:\d{2}\]/, /!?\[\[[^\]]+\]\]/, /https?:\/\/[^\s)\]>]+/, /#[A-Za-z][\w\/-]*/]
        for pattern in patterns {
            var left = all(rewritten, pattern) + all(gone, pattern)   // what's kept, plus what's declared removed
            for item in all(original, pattern) {
                guard let i = left.firstIndex(of: item) else { return "it would have lost \(item) without saying so" }
                left.remove(at: i)
            }
        }
        let size = { (s: String) in s.filter { !$0.isWhitespace }.count }
        if size(rewritten) + size(gone) < size(original) / 2 { return "it would have shortened the note too much" }
        // Every line must survive in substance (most of its words still somewhere in the note) or be listed as removed.
        let kept = words(rewritten + "\n" + gone)
        for line in original.components(separatedBy: "\n") where !line.hasPrefix("#") {
            let own = words(line)
            guard own.count >= 2 else { continue }
            if Double(own.filter(kept.contains).count) / Double(own.count) < 0.5 {
                return "it would have dropped \u{201C}\(line.trimmingCharacters(in: .whitespaces))\u{201D} without saying so"
            }
        }
        return nil
    }

    /// The meaningful words of a text, lowercased (no time stamps, checkboxes or short words).
    private static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !$0.allSatisfy(\.isNumber) })
    }

    /// Inserts at the end of the section whose heading text matches (`## Tasks`, `### Fuel-logger`…),
    /// or adds a new `## section` at the end of the note.
    static func insert(_ text: String, under section: String, in doc: String) -> String {
        // Already there word for word (same text, same time stamp): adding it again would duplicate it.
        if !text.isEmpty, doc.contains(text) { return doc }
        var lines = doc.components(separatedBy: "\n")
        let wanted = section.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespaces))
        // No section: add to the end of the note (for notes that are just a list).
        guard !wanted.isEmpty else {
            while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            return (lines + [text, ""]).joined(separator: "\n")
        }
        func level(_ line: String) -> Int? {
            let hashes = line.prefix { $0 == "#" }.count
            return hashes > 0 && line.dropFirst(hashes).hasPrefix(" ") ? hashes : nil
        }
        func title(_ line: String) -> String { line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) }

        if let start = lines.firstIndex(where: { level($0) != nil && $0.hasPrefix("##") && title($0).caseInsensitiveCompare(wanted) == .orderedSame }),
           let startLevel = level(lines[start]) {
            var end = start + 1
            while end < lines.count, !(level(lines[end]).map { $0 <= startLevel } ?? false) { end += 1 }
            // Drop empty template placeholders ("- ", "- [ ]") from this section; they're being filled now.
            let placeholders: Set<String> = ["-", "- [ ]"]
            let body = lines[(start + 1)..<end].filter { !placeholders.contains($0.trimmingCharacters(in: .whitespaces)) }
            lines.replaceSubrange((start + 1)..<end, with: body)
            end = start + 1 + body.count
            // Add after the section's own last line of content: before blank lines and before
            // any subsection (so "## Personal" doesn't land inside "### Fuel-logger").
            let ownEnd = lines[(start + 1)..<end].firstIndex { level($0) != nil } ?? end
            var at = start + 1
            for i in (start + 1)..<ownEnd where !lines[i].trimmingCharacters(in: .whitespaces).isEmpty { at = i + 1 }
            lines.insert(text, at: at)
            return lines.joined(separator: "\n")
        }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        return (lines + ["", "## " + wanted, text, ""]).joined(separator: "\n")
    }

    /// Reads, changes and writes a note as one coordinated step, so Obsidian or iCloud can't
    /// change it in between. Never writes over a note whose real contents are still in iCloud.
    private func update(_ url: URL, path: String, _ change: (String?) -> String) throws {
        guard !hasCloudOnlyCopy(url) else { throw VaultError.notDownloaded(path) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var coordError: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { u in
            do {
                let exists = FileManager.default.fileExists(atPath: u.path)
                if exists, !Self.isLocal(u) { throw VaultError.notDownloaded(path) }
                let current = exists ? try String(contentsOf: u, encoding: .utf8) : nil
                try change(current).write(to: u, atomically: true, encoding: .utf8)
            } catch { failure = error }
        }
        if let e = coordError ?? failure { throw e }
    }

    // MARK: - iCloud

    /// Makes sure each note is fully on this phone before Piko touches it, downloading any
    /// that are only in iCloud. Throws (and nothing gets written) if one can't be downloaded.
    func prepare(_ paths: [String], timeout: Duration = .seconds(30)) async throws {
        let urls = try paths.map { p -> (String, URL) in
            guard let u = url(for: p) else { throw VaultError.badPath(p) }
            return (p, u)
        }
        let waiting = urls.filter { hasCloudOnlyCopy($0.1) || (FileManager.default.fileExists(atPath: $0.1.path) && !Self.isLocal($0.1)) }
        for (path, url) in waiting {
            do { try FileManager.default.startDownloadingUbiquitousItem(at: url) }
            catch { throw VaultError.notDownloaded(path) }
        }
        let deadline = ContinuousClock.now + timeout
        for (path, url) in waiting {
            while !(FileManager.default.fileExists(atPath: url.path) && Self.isLocal(url)) {
                guard ContinuousClock.now < deadline else { throw VaultError.notDownloaded(path) }
                try await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// True when the file's contents are on this phone (always true outside iCloud).
    private static func isLocal(_ url: URL) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              v.isUbiquitousItem == true else { return true }
        return v.ubiquitousItemDownloadingStatus == .current
    }

    /// iOS shows a not-yet-downloaded "Note.md" as a hidden ".Note.md.icloud" placeholder.
    private func hasCloudOnlyCopy(_ url: URL) -> Bool {
        let placeholder = url.deletingLastPathComponent().appending(path: "." + url.lastPathComponent + ".icloud")
        return !FileManager.default.fileExists(atPath: url.path) && FileManager.default.fileExists(atPath: placeholder.path)
    }

    private static func placeholderName(_ name: String) -> String? {
        guard name.hasPrefix("."), name.hasSuffix(".icloud"), name.count > 8 else { return nil }
        return String(name.dropFirst().dropLast(7))
    }

    // MARK: - Paths

    /// Resolves a vault-relative path the model gave us, refusing anything that could land
    /// outside the vault or isn't a markdown note. Safe by construction: only plain path
    /// components are appended to the vault root (no "..", ".", hidden or empty parts).
    func url(for path: String) -> URL? {
        var clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasPrefix("/") { clean.removeFirst() }
        let parts = clean.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.isEmpty, !parts.contains(where: { $0.isEmpty || $0 == ".." || $0 == "." || $0.hasPrefix(".") || $0.contains("\\") })
        else { return nil }
        if !clean.lowercased().hasSuffix(".md") { clean += ".md" }
        return root.appending(path: clean, directoryHint: .notDirectory)
    }

    /// Path of a file inside the vault, relative to the vault root ("_inbox/2026-12-13.md").
    /// Compares canonical paths, because iOS can spell the same iCloud folder as
    /// "/private/var/mobile/…" or "/var/mobile/…".
    private func relative(_ url: URL) -> String {
        let base = Self.canonical(root)
        let full = Self.canonical(url)
        return full.hasPrefix(base + "/") ? String(full.dropFirst(base.count + 1)) : url.lastPathComponent
    }

    static func canonical(_ url: URL) -> String {
        var p = url.resolvingSymlinksInPath().path(percentEncoded: false)
        if p.hasPrefix("/private/") { p.removeFirst("/private".count) }
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        return p
    }
}

enum VaultError: LocalizedError {
    case badPath(String)
    case notDownloaded(String)
    case changed(String)
    var errorDescription: String? {
        switch self {
        case .badPath(let p): "Piko refused to write outside the vault: \(p)"
        case .changed(let p): "\(p) changed while Piko was working on it, so Piko left it alone. Try again."
        case .notDownloaded(let p): "\(p) is still in iCloud and couldn't be downloaded, so Piko didn't touch it. Your words are still here, and saved in Piko. Check your connection and try again."
        }
    }
}
