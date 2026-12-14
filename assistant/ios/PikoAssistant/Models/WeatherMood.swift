import Foundation

/// Piko's ambient look, borrowed from the desk display (`web/index.html`, `piko/moods.py`).
/// Chat moods (`PikoMood`) say what Piko is *doing*; a weather mood says what Piko is *wearing*.
enum WeatherMood: String, CaseIterable, Identifiable, Codable {
    case sunny, rainy, stormy, foggy, cold, windy, sleeping, telescope, pointing

    var id: String { rawValue }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// True for the looks that only make sense after dark.
    var isNightLook: Bool { self == .sleeping || self == .telescope }

    /// What Piko says — the display's `LINES` table.
    var lines: [String] {
        switch self {
        case .sunny:     ["Sun's out!", "Shades on ✌", "Perfect day!"]
        case .rainy:     ["Splish splash!", "Puddle time!", "I love rain!"]
        case .stormy:    ["Eep! Thunder!", "Hold me…", "Stay cozy!"]
        case .foggy:     ["Can't see a thing…", "Lantern on!", "Spooky fog…"]
        case .cold:      ["Brr… cocoa time", "So toasty ☕", "Bundle up!"]
        case .windy:     ["Whoaaa!", "Hold onto your hat!", "Wheee!"]
        case .sleeping:  ["zz… huh?", "five more minutes…", "zzz…"]
        case .telescope: ["Look! A meteor!", "Make a wish ✨", "So many stars!"]
        case .pointing:  ["Read this one!", "Wise words →", "Today's thought!"]
        }
    }

    /// Spoken description for VoiceOver.
    var outfit: String {
        switch self {
        case .sunny:     "wearing sunglasses"
        case .rainy:     "splashing in a puddle"
        case .stormy:    "hopping in a puddle during a storm"
        case .foggy:     "holding a lantern in the fog"
        case .cold:      "in a beanie, holding a mug of cocoa"
        case .windy:     "with a scarf flapping in the wind"
        case .sleeping:  "asleep in a nightcap"
        case .telescope: "stargazing through a telescope"
        case .pointing:  "pointing at today's quote"
        }
    }
}
