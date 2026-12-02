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

    /// WMO weather code + wind + temperature → mood. Same rules as the display.
    static func from(code: Int, windMph: Double, tempF: Double?) -> WeatherMood {
        if windMph >= 15 { return .windy }
        if let tempF, tempF < DisplayStore.coldF { return .cold }
        switch code {
        case ...3: return .sunny
        case 45..<50: return .foggy
        case 51..<68: return .rainy
        case 71..<78: return .cold
        case 80..<83: return .rainy
        case 95...: return .stormy
        default: return .sunny
        }
    }
}

/// Current conditions, either live from Open-Meteo or from the display's demo table.
nonisolated struct WeatherSnapshot: Codable, Equatable {
    var tempF: Double
    var code: Int
    var windMph: Double
    var humidity: Double?
    var highF: Double?
    var lowF: Double?
    var isLive: Bool
    var fetched: Date

    /// The display's `DEMO` table — used offline and when a look is forced.
    static func demo(_ m: WeatherMood) -> WeatherSnapshot {
        let (t, c, w, h, hi, lo): (Double, Int, Double, Double, Double, Double) = switch m {
        case .sunny:     (72, 0, 6, 41, 76, 58)
        case .rainy:     (57, 63, 9, 92, 60, 52)
        case .stormy:    (61, 95, 19, 95, 64, 55)
        case .foggy:     (55, 45, 4, 97, 61, 51)
        case .cold:      (41, 71, 7, 70, 45, 34)
        case .windy:     (63, 2, 24, 48, 66, 54)
        case .sleeping:  (52, 0, 3, 78, 66, 50)
        case .telescope: (50, 0, 2, 64, 63, 48)
        case .pointing:  (66, 1, 7, 55, 70, 56)
        }
        return WeatherSnapshot(tempF: t, code: c, windMph: w, humidity: h, highF: hi, lowF: lo,
                               isLive: false, fetched: .distantPast)
    }

    /// Short label + SF Symbol, mirroring `describe()` in the web simulator.
    func describe(night: Bool) -> (label: String, symbol: String) {
        if windMph >= 15 && code <= 3 { return ("Windy", "wind") }
        switch code {
        case 0: return night ? ("Clear night", "moon.stars.fill") : ("Sunny", "sun.max.fill")
        case 1...2: return ("Partly cloudy", night ? "cloud.moon.fill" : "cloud.sun.fill")
        case 3: return ("Overcast", "cloud.fill")
        case ..<50: return ("Foggy", "cloud.fog.fill")
        case ..<58: return ("Drizzle", "cloud.drizzle.fill")
        case ..<68: return ("Rain", "cloud.rain.fill")
        case ..<78: return ("Snow", "cloud.snow.fill")
        case ..<83: return ("Showers", "cloud.heavyrain.fill")
        case ..<90: return ("Snow showers", "cloud.snow.fill")
        default: return ("Thunderstorm", "cloud.bolt.rain.fill")
        }
    }
}

nonisolated struct DailyQuote: Codable, Equatable {
    var text: String
    var author: String
    var isLive = false

    /// The display's fallback Stoic quotes.
    static let stoic: [DailyQuote] = [
        .init(text: "The obstacle is the way.", author: "Marcus Aurelius"),
        .init(text: "We suffer more often in imagination than in reality.", author: "Seneca"),
        .init(text: "It's not what happens to you, but how you react to it that matters.", author: "Epictetus"),
        .init(text: "Waste no more time arguing what a good man should be. Be one.", author: "Marcus Aurelius"),
        .init(text: "Luck is what happens when preparation meets opportunity.", author: "Seneca"),
        .init(text: "No man is free who is not master of himself.", author: "Epictetus"),
        .init(text: "The happiness of your life depends upon the quality of your thoughts.", author: "Marcus Aurelius"),
        .init(text: "Begin at once to live, and count each separate day as a separate life.", author: "Seneca"),
        .init(text: "First say to yourself what you would be; then do what you have to do.", author: "Epictetus"),
        .init(text: "Very little is needed to make a happy life; it is all within yourself.", author: "Marcus Aurelius"),
        .init(text: "While we are postponing, life speeds by.", author: "Seneca"),
        .init(text: "Wealth consists not in having great possessions, but in having few wants.", author: "Epictetus"),
    ]
}

/// Big annual meteor showers — the offline stand-in for the display's astro feed.
/// On a clear night within a day of a peak, Piko gets the telescope out.
enum AstroEvents {
    static let showers: [(name: String, month: Int, day: Int)] = [
        ("Quadrantids", 1, 3), ("Lyrids", 4, 22), ("Eta Aquariids", 5, 6), ("Perseids", 8, 12),
        ("Orionids", 10, 21), ("Leonids", 11, 17), ("Geminids", 12, 13),
    ]

    static func event(near date: Date, calendar: Calendar = .current) -> String? {
        let year = calendar.component(.year, from: date)
        for s in showers {
            guard let peak = calendar.date(from: DateComponents(year: year, month: s.month, day: s.day, hour: 23)) else { continue }
            if abs(date.timeIntervalSince(peak)) < 30 * 3600 { return s.name }
        }
        return nil
    }
}
