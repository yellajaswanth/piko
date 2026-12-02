import Foundation

/// What Piko is doing right now. Drives the mascot's face, pose and the stage background.
enum PikoMood: String, CaseIterable, Identifiable {
    case idle        // waiting, gentle bob and blink
    case listening   // user is typing or talking: big eyes, ears up
    case thinking    // request is being classified / routed: eyes up, star pulses
    case speaking    // reply is streaming: mouth moves
    case happy       // reply landed / thumbs up
    case sleeping    // late at night / app idle
    case confused    // error, or "too much for on-device"

    var id: String { rawValue }

    var caption: String {
        switch self {
        case .idle:      "Ready when you are"
        case .listening: "Listening…"
        case .thinking:  "Thinking…"
        case .speaking:  "Talking"
        case .happy:     "Yay!"
        case .sleeping:  "zz…"
        case .confused:  "Hmm…"
        }
    }
}

/// Sensitivity tier from DESIGN.md §3.1.
enum PrivacyTier: String, CaseIterable, Identifiable, Codable {
    case `private` = "Private"
    case personal = "Personal"
    case `public` = "Public"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .private:  "lock.fill"
        case .personal: "person.crop.circle.badge.checkmark"
        case .public:   "globe"
        }
    }

    var blurb: String {
        switch self {
        case .private:  "Stays on this iPhone. Runs on Apple's on-device model."
        case .personal: "Can use cloud models. Names, emails and numbers are swapped for placeholders before sending."
        case .public:   "Can use any allowed model. Nothing personal detected."
        }
    }
}

/// The routing decision shown in the chip under every reply (DESIGN.md §3.5).
struct RouteInfo: Hashable {
    var tier: PrivacyTier
    var model: String
    var provider: String
    var redactions: [Redaction]
    var reasons: [String]
    var latencyMs: Int
    var costCents: Double

    struct Redaction: Hashable, Identifiable {
        var id: String { placeholder }
        var placeholder: String   // e.g. [PERSON_1]
        var kind: String          // e.g. Name
    }

    var isOnDevice: Bool { provider == "Apple" }
}

/// An action that needs a confirmation card before running (DESIGN.md §8).
struct PendingAction: Hashable {
    enum Kind: String { case calendarEvent = "New event", reminder = "New reminder" }
    enum Status { case pending, confirmed, cancelled }

    var kind: Kind
    var title: String
    var detail: String
    var when: String
    var status: Status = .pending
}

struct Message: Identifiable, Hashable {
    enum Role { case user, piko }

    let id = UUID()
    var role: Role
    var text: String
    var attachments: [String] = []         // SF symbol names for the demo
    var route: RouteInfo? = nil
    var action: PendingAction? = nil
    var isStreaming = false
    var feedback: Feedback? = nil

    enum Feedback { case up, down }
}

struct Conversation: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var updated: Date
    var messages: [Message]
    var pinned = false

    var preview: String {
        messages.last(where: { $0.role == .piko })?.text
            .replacingOccurrences(of: "**", with: "")
            .prefix(80).description ?? ""
    }
}
