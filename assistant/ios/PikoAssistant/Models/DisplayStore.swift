import Foundation
import Observation

/// The desk display's brain, on the phone: clock, Open-Meteo weather, the daily quote,
/// and the rules that turn them into Piko's ambient look. No API keys; everything is
/// cached so the app opens instantly and still looks right offline (falls back to the
/// display's demo table).
@Observable
final class DisplayStore {
    static let city = "San Francisco"
    static let latitude = 37.7749
    static let longitude = -122.4194
    static let coldF = 50.0

    /// Live conditions, if we've ever fetched them.
    private(set) var live: WeatherSnapshot?
    /// Today's live quote from ZenQuotes, if fetched.
    private(set) var liveQuote: DailyQuote?
    /// Which quote is showing (0 = today's).
    var quoteOffset = 0

    /// Ticks every 30 s so views that read `now` re-render as the day moves on.
    private(set) var now = Date.now

    /// Debug: force a look / an hour of day (like the web simulator's controls).
    var moodOverride: WeatherMood?
    var hourOverride: Double?

    private let defaults = UserDefaults.standard
    private var lastWeatherFetch = Date.distantPast

    init() {
        if let data = defaults.data(forKey: Keys.weather),
           let w = try? JSONDecoder().decode(WeatherSnapshot.self, from: data),
           Date.now.timeIntervalSince(w.fetched) < 6 * 3600 {
            live = w
        }
        if let data = defaults.data(forKey: Keys.quote),
           let q = try? JSONDecoder().decode(CachedQuote.self, from: data),
           Calendar.current.isDateInToday(q.day) {
            liveQuote = q.quote
        }
        #if DEBUG
        if let m = defaults.string(forKey: "deskMood") { moodOverride = WeatherMood(rawValue: m) }
        if defaults.object(forKey: "deskHour") != nil { hourOverride = defaults.double(forKey: "deskHour") }
        #endif
    }

    // MARK: Time

    func hour(at date: Date) -> Double {
        if let hourOverride { return hourOverride }
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 + Double(c.second ?? 0) / 3600
    }

    /// The display's clock face time (honours a forced hour).
    func clockDate(at date: Date) -> Date {
        guard let hourOverride else { return date }
        let h = Int(hourOverride), m = Int((hourOverride - Double(h)) * 60)
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: date) ?? date
    }

    /// Piko is asleep 22:00–06:00.
    static func isNight(_ h: Double) -> Bool { h < 6 || h >= 22 }
    /// Sky/icon "night": a little wider than sleeping hours.
    static func isDark(_ h: Double) -> Bool { isNight(h) || h < 6.5 || h >= 19.5 }
    /// Brightness schedule from config.yaml: dimmed 21:00–07:00.
    static func isDimmed(_ h: Double) -> Bool { h >= 21 || h < 7 }

    // MARK: Look

    /// Piko's full ambient look — sleeping at night, telescope on meteor-shower nights.
    func look(at date: Date) -> WeatherMood {
        if let moodOverride { return moodOverride }
        let h = hour(at: date)
        if Self.isNight(h) {
            if astroEvent(at: date) != nil, (live?.code ?? 0) <= 3 { return .telescope }
            return .sleeping
        }
        return dayLook
    }

    /// Weather-only look (never a night look) — what Piko wears while chatting.
    var dayLook: WeatherMood {
        if let moodOverride, !moodOverride.isNightLook, moodOverride != .pointing { return moodOverride }
        guard let live else { return .sunny }
        return WeatherMood.from(code: live.code, windMph: live.windMph, tempF: live.tempF)
    }

    /// Conditions shown on cards: live in auto mode, otherwise the demo set for the look.
    func weather(at date: Date) -> WeatherSnapshot {
        if moodOverride == nil, let live { return live }
        return .demo(look(at: date))
    }

    func astroEvent(at date: Date) -> String? {
        if moodOverride == .telescope { return "Meteor shower" }
        return AstroEvents.event(near: date)
    }

    /// "68° Sunny" etc. for the home glance.
    func summary(at date: Date) -> (temp: String, label: String, symbol: String) {
        let w = weather(at: date)
        let d = w.describe(night: Self.isDark(hour(at: date)))
        return ("\(Int(w.tempF.rounded()))°", d.label, d.symbol)
    }

    /// A weather-aware hello for the home stage bubble.
    func greeting(at date: Date) -> String {
        let look = look(at: date)
        let w = weather(at: date)
        var line = look.lines.randomElement() ?? ""
        if let last = line.last, last.isLetter { line += "." }
        switch look {
        case .sleeping: return "\(line) It's late — I'm still here if you need me."
        case .telescope: return "\(line) Clear skies tonight."
        default:
            let label = w.describe(night: Self.isDark(hour(at: date))).label.lowercased()
            return "\(line) \(Int(w.tempF.rounded()))° and \(label) in \(Self.city)."
        }
    }

    // MARK: Quote

    private var quotes: [DailyQuote] {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: now) ?? 0
        let n = DailyQuote.stoic.count
        let stoic = (0..<n).map { DailyQuote.stoic[(day + $0) % n] }
        return (liveQuote.map { [$0] } ?? []) + stoic
    }

    var quote: DailyQuote {
        let all = quotes
        return all[((quoteOffset % all.count) + all.count) % all.count]
    }

    func nextQuote() { quoteOffset += 1 }

    // MARK: Fetching

    /// Runs for the life of the app: refresh weather every 10 min, the quote once a day.
    func run() async {
        while !Task.isCancelled {
            now = .now
            if Date.now.timeIntervalSince(lastWeatherFetch) > 10 * 60 {
                lastWeatherFetch = .now
                await refreshWeather()
            }
            if liveQuote == nil { await refreshQuote() }
            try? await Task.sleep(for: .seconds(30))
        }
    }

    func refreshWeather() async {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: "\(Self.latitude)"),
            .init(name: "longitude", value: "\(Self.longitude)"),
            .init(name: "current", value: "temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            .init(name: "forecast_days", value: "1"),
            .init(name: "temperature_unit", value: "fahrenheit"),
            .init(name: "wind_speed_unit", value: "mph"),
            .init(name: "timezone", value: "auto"),
        ]
        do {
            let (data, _) = try await URLSession.shared.data(from: c.url!)
            let r = try JSONDecoder().decode(OpenMeteo.self, from: data)
            let w = WeatherSnapshot(tempF: r.current.temperature, code: r.current.code, windMph: r.current.wind,
                                    humidity: r.current.humidity, highF: r.daily.max.first, lowF: r.daily.min.first,
                                    isLive: true, fetched: .now)
            live = w
            defaults.set(try? JSONEncoder().encode(w), forKey: Keys.weather)
        } catch {
            // Keep whatever we had; cards fall back to demo weather.
        }
    }

    func refreshQuote() async {
        do {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "https://zenquotes.io/api/today")!)
            let items = try JSONDecoder().decode([ZenQuote].self, from: data)
            // ZenQuotes answers rate limits with a "quote" from itself — ignore that.
            guard let z = items.first, !z.q.isEmpty, !z.a.lowercased().contains("zenquotes") else { return }
            let q = DailyQuote(text: z.q.trimmingCharacters(in: .whitespacesAndNewlines), author: z.a, isLive: true)
            liveQuote = q
            defaults.set(try? JSONEncoder().encode(CachedQuote(day: .now, quote: q)), forKey: Keys.quote)
        } catch {}
    }

    // MARK: Wire formats

    private enum Keys {
        static let weather = "display.weather"
        static let quote = "display.quote"
    }

    nonisolated private struct CachedQuote: Codable {
        var day: Date
        var quote: DailyQuote
    }

    nonisolated private struct ZenQuote: Decodable { let q: String; let a: String }

    nonisolated private struct OpenMeteo: Decodable {
        struct Current: Decodable {
            let temperature: Double
            let humidity: Double?
            let code: Int
            let wind: Double
            enum CodingKeys: String, CodingKey {
                case temperature = "temperature_2m", humidity = "relative_humidity_2m"
                case code = "weather_code", wind = "wind_speed_10m"
            }
        }
        struct Daily: Decodable {
            let max: [Double]
            let min: [Double]
            enum CodingKeys: String, CodingKey { case max = "temperature_2m_max", min = "temperature_2m_min" }
        }
        let current: Current
        let daily: Daily
    }
}
