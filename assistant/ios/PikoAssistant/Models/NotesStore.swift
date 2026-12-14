import Foundation

/// One brain dump, start to finish: talk or type → Claude files it → notes land in the vault.
@Observable
final class NotesStore {
    enum Phase: Equatable { case writing, filing, filed, failed(String) }

    var draft = ""
    private(set) var phase: Phase = .writing
    private(set) var plan: FilingPlan?
    private(set) var newNotes: Set<String> = []
    /// Reminders and events added to Apple's apps for this dump.
    private(set) var added: [AppleOrganizer.Added] = []
    private let organizer = AppleOrganizer()
    /// Claude's plan for a dump whose filing failed part way. Trying again reuses it (instead
    /// of asking Claude for a differently worded one), and anything already written is skipped.
    private var unfinished: (dump: String, plan: FilingPlan)?

    let vault = Vault()
    let ears = Transcriber()
    let tidier: DayTidier
    /// When this dump began (first word typed or mic tapped), for its [09:30] time stamp.
    private var startedAt: Date?

    init() {
        tidier = DayTidier(vault: vault)
        ears.vocabulary = { [weak self] in self?.vault.vocabulary() ?? [] }
        ears.onFinish = { [weak self] heard in
            guard let self else { return }
            self.draft = self.join(self.draft, heard)
        }
    }

    var hasKey: Bool { !(Keychain.apiKey ?? "").isEmpty }

    /// What's on screen while talking: the typed draft plus what's being heard live.
    var text: String {
        get { ears.isListening || ears.isCatchingUp ? join(draft, ears.heard) : draft }
        set {
            if draft.isEmpty, !newValue.isEmpty, startedAt == nil { startedAt = .now }
            draft = newValue
        }
    }

    func toggleMic() async {
        if ears.isListening {
            ears.stop()
        } else {
            if startedAt == nil { startedAt = .now }
            await ears.start()
        }
    }

    func file() async {
        // One filing at a time: a quick double tap on "File it" used to file the same dump twice.
        guard phase != .filing, phase != .filed, !ears.isListening, !ears.isCatchingUp else { return }
        let dump = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !dump.isEmpty else { return }
        guard let key = Keychain.apiKey, !key.isEmpty else { phase = .failed(NoteTakerError.noKey.localizedDescription); return }

        phase = .filing
        // Keep the raw words first (in the app, not the vault), so nothing is lost if filing fails.
        PikoFiles.saveDump(dump)
        do {
            let now = Date.now
            vault.refreshDailyNotes()
            let today = vault.dailyPath(for: now)
            try await vault.prepare([today] + (vault.dailyNotes.template.map { [$0] } ?? []))
            let starter = vault.newDailyNote(for: now)
            let todayDoc = vault.read(today)

            let plan: FilingPlan
            if let unfinished, unfinished.dump == dump {
                plan = unfinished.plan
            } else {
                plan = try await NoteTaker(apiKey: key).plan(
                    dump: dump, vaultMap: vault.map(), preferences: PikoFiles.preferences,
                    todayNote: today, todayOutline: Vault.headings(todayDoc ?? starter), todayExists: todayDoc != nil, now: now)
                unfinished = (dump, plan)
            }

            // Follow the vault as it is: anything not aimed at an existing note (or at a
            // template) goes into today's daily note. Piko never invents files or folders.
            let notes = plan.notes.map { note -> FilingPlan.Note in
                var note = note
                if vault.same(note.path, today) || !vault.exists(note.path) || vault.isTemplate(note.path) { note.path = today }
                return note
            }
            // Every note Piko will touch must be fully on the phone before anything is written,
            // so a note that's still in iCloud is never replaced by a fresh one.
            try await vault.prepare(notes.map(\.path))
            var created: Set<String> = []
            let time = Vault.timeString(startedAt ?? now)
            for note in notes {
                let isToday = note.path == today
                let content = isToday ? Vault.stamp(note.content, time: time) : note.content
                if try vault.append(content, to: note.path, section: note.section, newNote: isToday ? starter : nil) {
                    created.insert(note.path)
                }
            }
            PikoFiles.learn(plan.learned)
            DayTidier.noteDump(on: now)
            self.plan = FilingPlan(notes: notes.map { n in
                var n = n
                if n.path == today { n.content = Vault.stamp(n.content, time: time) }
                return n
            }, reminders: plan.reminders, events: plan.events, learned: plan.learned, summary: plan.summary)
            unfinished = nil
            added = await organizer.add(reminders: plan.reminders, events: plan.events)
            newNotes = created
            phase = .filed
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func startOver() {
        draft = ""
        unfinished = nil
        startedAt = nil
        plan = nil
        newNotes = []
        added = []
        phase = .writing
    }

    func dismissError() { phase = .writing }

    var preferences: String {
        get { PikoFiles.preferences }
        set { PikoFiles.preferences = newValue }
    }

    private func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespacesAndNewlines), b = b.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + "\n" + b
    }
}
