import EventKit
import Foundation

/// Adds the reminders and events Claude found in a dump to Apple Reminders and Calendar.
/// Calendar access is add-only: Piko can create events but never reads your calendar.
@MainActor
final class AppleOrganizer {
    static let remindersKey = "addReminders"
    static let eventsKey = "addEvents"
    static var addsReminders: Bool { UserDefaults.standard.object(forKey: remindersKey) as? Bool ?? true }
    static var addsEvents: Bool { UserDefaults.standard.object(forKey: eventsKey) as? Bool ?? true }

    /// One line on the receipt: what was added (or why it wasn't).
    struct Added: Hashable {
        enum Kind { case reminder, event }
        var kind: Kind
        var title: String
        var when: String
        var problem: String?
    }

    private let store = EKEventStore()

    func add(reminders: [FilingPlan.Reminder], events: [FilingPlan.Event]) async -> [Added] {
        var added: [Added] = []
        let reminders = Self.addsReminders ? reminders.filter { !$0.title.isEmpty } : []
        let events = Self.addsEvents ? events.filter { !$0.title.isEmpty } : []

        if !reminders.isEmpty {
            let allowed = await remindersAllowed()
            for r in reminders {
                let due = Self.parse(r.due)
                var item = Added(kind: .reminder, title: r.title, when: Self.describe(due))
                if allowed { item.problem = save(r, due: due) }
                else { item.problem = "Reminders access is off (Settings › Piko › Reminders)." }
                added.append(item)
            }
        }
        if !events.isEmpty {
            let allowed = await eventsAllowed()
            for e in events {
                let start = Self.parse(e.start)
                var item = Added(kind: .event, title: e.title, when: Self.describe(start))
                if start == nil { item.problem = "No date was given, so it wasn't added." }
                else if !allowed { item.problem = "Calendar access is off (Settings › Piko › Calendars)." }
                else { item.problem = save(e, start: start!, end: Self.parse(e.end)) }
                added.append(item)
            }
        }
        return added
    }

    // MARK: - Saving

    private func save(_ r: FilingPlan.Reminder, due: When?) -> String? {
        guard let list = store.defaultCalendarForNewReminders() else { return "No default Reminders list." }
        let reminder = EKReminder(eventStore: store)
        reminder.title = r.title
        reminder.notes = r.notes.isEmpty ? nil : r.notes
        reminder.calendar = list
        if let due {
            let parts: Set<Calendar.Component> = due.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
            reminder.dueDateComponents = Calendar.current.dateComponents(parts, from: due.date)
            // A time means "alert me then"; a day only shows up on that day (Reminders' own setting).
            if due.hasTime { reminder.addAlarm(EKAlarm(absoluteDate: due.date)) }
        }
        do { try store.save(reminder, commit: true); return nil }
        catch { return error.localizedDescription }
    }

    private func save(_ e: FilingPlan.Event, start: When, end: When?) -> String? {
        guard let calendar = store.defaultCalendarForNewEvents else { return "No default calendar." }
        let event = EKEvent(eventStore: store)
        event.title = e.title
        event.calendar = calendar
        event.location = e.location.isEmpty ? nil : e.location
        event.notes = e.notes.isEmpty ? nil : e.notes
        if start.hasTime {
            event.startDate = start.date
            // No end given: an hour.
            event.endDate = end.flatMap { $0.hasTime && $0.date > start.date ? $0.date : nil } ?? start.date.addingTimeInterval(3600)
        } else {
            event.isAllDay = true
            event.startDate = start.date
            event.endDate = end.flatMap { $0.date >= start.date ? $0.date : nil } ?? start.date
        }
        do { try store.save(event, span: .thisEvent, commit: true); return nil }
        catch { return error.localizedDescription }
    }

    // MARK: - Permission

    private func remindersAllowed() async -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: return true
        case .notDetermined: return (try? await store.requestFullAccessToReminders()) ?? false
        default: return false
        }
    }

    private func eventsAllowed() async -> Bool {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .writeOnly: return true
        case .notDetermined: return (try? await store.requestWriteOnlyAccessToEvents()) ?? false
        default: return false
        }
    }

    // MARK: - Dates

    struct When { var date: Date; var hasTime: Bool }

    /// Reads "2026-12-20T09:00" or "2026-12-20" as local time.
    nonisolated static func parse(_ text: String) -> When? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        for (format, hasTime) in [("yyyy-MM-dd'T'HH:mm", true), ("yyyy-MM-dd'T'HH:mm:ss", true), ("yyyy-MM-dd", false)] {
            f.dateFormat = format
            if let date = f.date(from: text) { return When(date: date, hasTime: hasTime) }
        }
        return nil
    }

    nonisolated static func describe(_ when: When?) -> String {
        guard let when else { return "No date" }
        let day = when.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return when.hasTime ? day + ", " + when.date.formatted(date: .omitted, time: .shortened) : day
    }
}
