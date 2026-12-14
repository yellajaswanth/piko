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

    /// Read aloud by VoiceOver for the mascot.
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
