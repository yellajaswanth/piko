import BackgroundTasks
import Foundation

/// Rewrites a daily note so it reads clearly, organized by theme and time, with an
/// "At a glance" summary. Runs when you tap Tidy, and on its own each evening.
///
/// Safe by design:
/// - the note is backed up first (Files › On My iPhone › Piko › Backups);
/// - the rewrite is checked: same open and done tasks, every time stamp, link, embed, URL and tag;
/// - it's written only if the note hasn't changed meanwhile;
/// - the last tidy can be undone.
@Observable
final class DayTidier {
    enum State: Equatable { case idle, working, done, failed(String) }

    private(set) var state: State = .idle
    /// The last automatic tidy's problem, shown in Settings (automatic runs never pop up errors).
    private(set) var autoProblem: String? = UserDefaults.standard.string(forKey: "autoTidyProblem")
    private var last: (path: String, before: String, after: String)?
    /// What the last tidy or change did: summary, fixes, removals, questions.
    private(set) var result: TidyResult?
    /// Which day the last result was for, e.g. "2026-12-13".
    private(set) var resultDay = ""
    var canUndo: Bool { last != nil }
    let vault: Vault

    init(vault: Vault) { self.vault = vault }

    // MARK: - Settings

    static let autoKey = "autoTidy"
    static let timeKey = "autoTidyMinutes"   // minutes after midnight
    static var isAuto: Bool { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
    static var minutes: Int { UserDefaults.standard.object(forKey: timeKey) as? Int ?? 21 * 60 + 30 }

    /// Called after each successful filing, so the evening tidy knows there's something new.
    static func noteDump(on date: Date = .now) {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "dumped-" + Vault.dayString(date))
    }

    // MARK: - Tidying

    /// Tidies the daily note for `date`, or with `request`, makes just that change. Returns true if it did.
    @discardableResult
    func tidy(day date: Date = .now, request: String = "", automatic: Bool = false) async -> Bool {
        guard state != .working else { return false }
        state = .working
        do {
            result = try await run(date, request: request)
            resultDay = Vault.dayString(date)
            state = .done
            if automatic { setAutoProblem(nil) }
            return true
        } catch {
            if automatic {
                state = .idle
                setAutoProblem(error.localizedDescription)
            } else {
                state = .failed(error.localizedDescription)
            }
            return false
        }
    }

    private func run(_ date: Date, request: String) async throws -> TidyResult {
        guard let key = Keychain.apiKey, !key.isEmpty else { throw NoteTakerError.noKey }
        vault.refreshDailyNotes()
        let path = vault.dailyPath(for: date)
        let day = Vault.dayString(date)
        try await vault.prepare([path])
        // Needs at least two lines of content besides the title.
        guard let original = vault.read(path),
              original.split(separator: "\n").filter({ !$0.hasPrefix("# ") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }).count >= 2
        else { throw TidyError.nothing(path) }

        let (frontmatter, body) = Vault.splitFrontmatter(original)
        let result = try await NoteTaker(apiKey: key).tidy(note: body, day: day, preferences: PikoFiles.preferences,
                                                           names: vault.vocabulary(), request: request)
        let rewritten = result.note.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        if rewritten == body.trimmingCharacters(in: .whitespacesAndNewlines) + "\n" { return result }
        if let problem = Vault.tidyProblem(original: body, rewritten: rewritten, removed: result.removed,
                                           asked: !request.trimmingCharacters(in: .whitespaces).isEmpty) {
            throw TidyError.unsafe(problem)
        }

        let full = frontmatter + rewritten
        PikoFiles.backup(original, day: day)
        try vault.replace(path, with: full, ifStill: original)
        last = (path, original, full)
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "tidied-" + day)
        return result
    }

    /// Puts the note back the way it was before the last tidy (if it hasn't been edited since).
    func undo() {
        guard let last else { return }
        do {
            try vault.replace(last.path, with: last.before, ifStill: last.after)
            self.last = nil
            result = nil
            state = .idle
        } catch {
            state = .failed("Couldn't undo: \(error.localizedDescription) The original is in Piko › Backups.")
        }
    }

    func dismiss() { if state != .working { state = .idle } }

    var lastPath: String? { last?.path }

    // MARK: - Automatic evening tidy

    /// Tidies yesterday's note, and today's once it's past the evening time, if there were
    /// dumps since the last tidy. Called when Piko opens and from the background task.
    func runIfDue(now: Date = .now) async {
        guard Self.isAuto else { return }
        for date in Self.dueDays(now: now) where !Task.isCancelled {
            await tidy(day: date, automatic: true)
        }
    }

    static func dueDays(now: Date = .now) -> [Date] {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let minutesNow = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        func needsTidy(_ d: Date) -> Bool {
            let day = Vault.dayString(d)
            return UserDefaults.standard.double(forKey: "dumped-" + day) > UserDefaults.standard.double(forKey: "tidied-" + day)
        }
        return [yesterday].filter(needsTidy) + (minutesNow >= minutes && needsTidy(now) ? [now] : [])
    }

    private func setAutoProblem(_ problem: String?) {
        autoProblem = problem
        UserDefaults.standard.set(problem, forKey: "autoTidyProblem")
    }

    // MARK: - Background task

    static let taskID = "dev.piko.assistant.tidy"

    /// Must run before the app finishes launching.
    static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: .main) { task in
            MainActor.assumeIsolated { handle(task) }
        }
    }

    private static func handle(_ task: BGTask) {
        scheduleBackgroundTask()
        let tidier = DayTidier(vault: Vault())
        let work = Task { await tidier.runIfDue() }
        task.expirationHandler = { work.cancel() }
        Task {
            await work.value
            task.setTaskCompleted(success: true)
        }
    }

    /// Asks iOS to run the tidy around the evening time. iOS picks the exact moment (often
    /// later, e.g. while charging); if it doesn't, the tidy runs next time Piko opens.
    static func scheduleBackgroundTask() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        guard isAuto else { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var next = calendar.date(byAdding: .minute, value: minutes, to: today)!
        if next <= .now { next = calendar.date(byAdding: .day, value: 1, to: next)! }
        let request = BGProcessingTaskRequest(identifier: taskID)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = next
        try? BGTaskScheduler.shared.submit(request)
    }
}

enum TidyError: LocalizedError {
    case nothing(String)
    case unsafe(String)
    var errorDescription: String? {
        switch self {
        case .nothing(let p): "There's nothing to tidy in \(p) yet."
        case .unsafe(let why): "Piko didn't tidy the note because \(why). Your note is unchanged."
        }
    }
}
