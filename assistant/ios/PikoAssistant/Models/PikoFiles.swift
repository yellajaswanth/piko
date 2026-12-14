import Foundation

/// Piko's own files, kept in the app (Files › On My iPhone › Piko › Piko), never in the vault:
/// - `Dumps/<date>.md`: every dump word for word, so nothing is lost if filing fails;
/// - `Preferences.md`: how you like things organized, read before every filing.
enum PikoFiles {
    static let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appending(path: "Piko", directoryHint: .isDirectory)
    private static let preferencesURL = folder.appending(path: "Preferences.md")

    static let startingPreferences = """
    # How Piko organizes my notes

    Piko reads this before filing anything. Edit it freely; Piko also adds rules it learns.

    ## Rules
    - Put everything in today's daily note, unless I name another note that already exists.
    - Group things under short `##` topic sections. Reuse sections already in the note.
    - Keep my wording. Tidy it into short bullets; don't add things I didn't say.
    - Tasks are `- [ ]` checkboxes.
    """

    static var preferences: String {
        get { (try? String(contentsOf: preferencesURL, encoding: .utf8)) ?? startingPreferences }
        set { write(newValue, to: preferencesURL) }
    }

    /// Adds learned rules under "## Learned".
    static func learn(_ rules: [String]) {
        let rules = rules.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !rules.isEmpty else { return }
        let day = Vault.dayString(.now)
        let lines = rules.map { "- \($0) _(learned \(day))_" }.joined(separator: "\n")
        preferences = Vault.insert(lines, under: "Learned", in: preferences)
    }

    static func saveDump(_ dump: String) {
        let url = folder.appending(path: "Dumps/\(Vault.dayString(.now)).md")
        let time = Date.now.formatted(date: .omitted, time: .shortened)
        let doc = (try? String(contentsOf: url, encoding: .utf8)) ?? "# \(Vault.dayString(.now))\n"
        write(Vault.insert(dump, under: time, in: doc), to: url)
    }

    /// A copy of a note before Piko tidies it: Backups/<date> <time>.md.
    static func backup(_ note: String, day: String) {
        let time = Vault.timeString(.now).replacingOccurrences(of: ":", with: "")
        write(note, to: folder.appending(path: "Backups/\(day) \(time).md"))
    }

    private static func write(_ text: String, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}
