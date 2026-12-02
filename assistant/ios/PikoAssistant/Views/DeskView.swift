import SwiftUI

/// "Desk" — the Piko desk display, on the phone. Sky that follows the hour, Piko in the
/// live weather look standing on the hills, and a glass panel with the clock, weather
/// and the daily quote. Keeps the screen awake so it works as a bedside / desk clock.
struct DeskView: View {
    @Environment(DisplayStore.self) private var display
    @Environment(\.dismiss) private var dismiss

    @State private var bubble: String?
    @State private var bubbleTask: Task<Void, Never>?
    @State private var pointingUntil = Date.distantPast
    @State private var pokes = 0
    @State private var reaction = PokeReaction.jump
    @State private var bursts: [Burst] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let date = tl.date
            let h = display.hour(at: date)
            let look = date < pointingUntil ? .pointing : display.look(at: date)

            GeometryReader { geo in
                let size = geo.size
                let hillTop: CGFloat = 0.75
                let groundY = size.height * (hillTop + (1 - hillTop) * 0.6)
                let pikoW = min(size.width * 0.5, 280)
                let pikoH = pikoW * 380 / 400
                let pikoTop = groundY - pikoH * 354 / 380

                ZStack(alignment: .topLeading) {
                    DeskSceneLayer(layer: .back, hour: h, mood: look, hillTop: hillTop)

                    piko(look)
                        .frame(width: pikoW, height: pikoH)
                        .position(x: size.width / 2, y: pikoTop + pikoH / 2)

                    DeskSceneLayer(layer: .front, hour: h, mood: look, hillTop: hillTop)

                    ForEach(bursts) { b in
                        BurstParticle(burst: b)
                            .position(x: size.width / 2, y: pikoTop + pikoH * 0.55)
                    }

                    if let bubble {
                        SpeechBubble(text: bubble)
                            .environment(\.colorScheme, .light)
                            .fixedSize()
                            .id(bubble)
                            .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                            .position(x: size.width / 2, y: pikoTop - 18)
                    }

                    // Brightness schedule: the panel dims 21:00–07:00.
                    if DisplayStore.isDimmed(h) {
                        Color.black.opacity(0.22).allowsHitTesting(false)
                    }

                    panel(date: date, hour: h, look: look)
                        .padding(.horizontal, 16)
                        .padding(.top, geo.safeAreaInsets.top + 8)
                        .frame(width: size.width)
                }
                .ignoresSafeArea()
            }
            .onChange(of: look, initial: true) { old, new in
                if old != new || bubble == nil { say(new.lines.randomElement() ?? "", for: 2.6) }
            }
        }
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .animation(.spring(duration: 0.4, bounce: 0.4), value: bubble)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .gesture(DragGesture(minimumDistance: 40).onEnded { v in
            if v.translation.height > 120, abs(v.translation.width) < 100 { dismiss() }
        })
    }

    // MARK: Piko

    private func piko(_ look: WeatherMood) -> some View {
        PikoView(mood: .idle, weather: look)
            .keyframeAnimator(initialValue: PokeFX(), trigger: pokes) { content, v in
                content
                    .scaleEffect(x: v.sx, y: v.sy, anchor: .bottom)
                    .rotationEffect(.degrees(v.rot))
                    .offset(y: v.y)
            } keyframes: { _ in
                let k = reaction.keys
                KeyframeTrack(\.y) {
                    MoveKeyframe(0)
                    CubicKeyframe(k.y[0], duration: 0.28); CubicKeyframe(k.y[1], duration: 0.28); CubicKeyframe(0, duration: 0.24)
                }
                KeyframeTrack(\.sx) {
                    MoveKeyframe(k.sx[0])
                    CubicKeyframe(k.sx[1], duration: 0.28); CubicKeyframe(k.sx[2], duration: 0.24); CubicKeyframe(1, duration: 0.22)
                }
                KeyframeTrack(\.sy) {
                    MoveKeyframe(k.sy[0])
                    CubicKeyframe(k.sy[1], duration: 0.28); CubicKeyframe(k.sy[2], duration: 0.24); CubicKeyframe(1, duration: 0.22)
                }
                KeyframeTrack(\.rot) {
                    MoveKeyframe(0)
                    CubicKeyframe(k.rot[0], duration: k.rotStep); CubicKeyframe(k.rot[1], duration: k.rotStep)
                    CubicKeyframe(k.rot[2], duration: k.rotStep); CubicKeyframe(k.rot[3], duration: k.rotStep)
                    CubicKeyframe(k.rot[4], duration: k.rotStep)
                    MoveKeyframe(0)
                }
            }
            .contentShape(.rect)
            .onTapGesture { poke(look) }
            .sensoryFeedback(.impact(weight: .light), trigger: pokes)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Pokes Piko")
            .accessibilityAction { poke(look) }
    }

    private func poke(_ look: WeatherMood) {
        reaction = look == .sleeping ? .squish : PokeReaction.allCases.randomElement()!
        pokes += 1
        say(look.lines.randomElement() ?? "", for: 2)
        let glyphs = look == .sleeping ? ["💤"] : ["✨", "⭐", "💛", "✨"]
        let new = (0..<10).map { _ in Burst(glyph: glyphs.randomElement()!) }
        bursts.append(contentsOf: new)
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            bursts.removeAll { b in new.contains { $0.id == b.id } }
        }
    }

    private func say(_ text: String, for seconds: Double) {
        bubbleTask?.cancel()
        bubble = text
        bubbleTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            bubble = nil
        }
    }

    // MARK: Panel

    private func panel(date: Date, hour h: Double, look: WeatherMood) -> some View {
        let clock = display.clockDate(at: date)
        let wx = display.weather(at: date)
        let night = DisplayStore.isDark(h)
        let (label, symbol) = wx.describe(night: night)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                DeskClock(date: clock)
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    #if DEBUG
                    DeskDebugMenu()
                    #endif
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close desk display")
                }
            }

            HStack {
                Text(clock, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .opacity(0.9)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Circle().fill(wx.isLive ? Color(hex: 0x7EE08A) : Theme.amber).frame(width: 7, height: 7)
                    Text(wx.isLive ? "\(DisplayStore.city) · live" : "Demo weather")
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.white.opacity(0.14), in: .capsule)
                .accessibilityElement(children: .combine)
            }

            weatherCard(wx, label: label, symbol: symbol, night: night, date: date)
            quoteView
        }
        .foregroundStyle(.white)
        .padding(18)
        .glassEffect(.regular.tint(Color(hex: 0x0A1022).opacity(0.28)), in: .rect(cornerRadius: 32))
    }

    private func weatherCard(_ wx: WeatherSnapshot, label: String, symbol: String, night: Bool, date: Date) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 42))
                    .frame(width: 56)
                    .shadow(color: .black.opacity(0.18), radius: 7, y: 4)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(Int(wx.tempF.rounded()))")
                            .font(.system(size: 46, weight: .semibold, design: .rounded))
                            .contentTransition(.numericText())
                        Text("°F").font(.system(.title3, design: .rounded, weight: .semibold)).opacity(0.7)
                    }
                    Text(night && look(at: date) == .telescope ? "\(label) · \(display.astroEvent(at: date) ?? "")" : label)
                        .font(.system(.headline, design: .rounded))
                        .opacity(0.9)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(Int(wx.tempF.rounded())) degrees, \(label)")

            HStack(spacing: 8) {
                stat("Wind", "\(Int(wx.windMph.rounded())) mph")
                stat("Humidity", wx.humidity.map { "\(Int($0.rounded()))%" } ?? "—")
                stat("High / Low", wx.highF.map { hi in "\(Int(hi.rounded()))° / \(Int((wx.lowF ?? hi).rounded()))°" } ?? "—")
            }
        }
        .padding(14)
        .background(.white.opacity(0.10), in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.1)))
    }

    private func look(at date: Date) -> WeatherMood { display.look(at: date) }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold)).tracking(0.8).opacity(0.65)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(value)
                .font(.system(.headline, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.black.opacity(0.14), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private var quoteView: some View {
        let q = display.quote
        return Button {
            withAnimation(.easeInOut(duration: 0.35)) { display.nextQuote() }
            pointingUntil = .now.addingTimeInterval(3.5)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text("“")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.star)
                    .frame(height: 16, alignment: .top)
                    .accessibilityHidden(true)
                Text(q.text)
                    .font(.system(.body, design: .serif, weight: .medium).italic())
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                Text("— \(q.author)")
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quote: \(q.text), by \(q.author)")
        .accessibilityHint("Shows another quote")
    }
}

// MARK: - Clock

private struct DeskClock: View {
    var date: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 68

    var body: some View {
        let hour = Calendar.current.component(.hour, from: date)
        let second = Calendar.current.component(.second, from: date)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)))
            Text(":").opacity(reduceMotion || second.isMultiple(of: 2) ? 1 : 0.25)
                .padding(.horizontal, 1)
            Text(date, format: .dateTime.minute(.twoDigits))
            Text(hour < 12 ? "AM" : "PM")
                .font(.system(size: size * 0.3, weight: .medium, design: .rounded))
                .opacity(0.8)
                .padding(.leading, 8)
        }
        .font(.system(size: min(size, 96), weight: .semibold, design: .rounded))
        .monospacedDigit()
        .tracking(-1.5)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: .dateTime.hour().minute()))
    }
}

// MARK: - Poke reactions (the display's jump / squish / wiggle / spin)

private struct PokeFX {
    var y: CGFloat = 0
    var sx: CGFloat = 1
    var sy: CGFloat = 1
    var rot: Double = 0
}

private enum PokeReaction: CaseIterable {
    case jump, squish, wiggle, spin

    struct Keys { var y: [CGFloat]; var sx: [CGFloat]; var sy: [CGFloat]; var rot: [Double]; var rotStep: Double }

    var keys: Keys {
        switch self {
        case .jump:   Keys(y: [-110, 0], sx: [1.15, 0.92, 1.18], sy: [0.85, 1.1, 0.84], rot: [0, 0, 0, 0, 0], rotStep: 0.16)
        case .squish: Keys(y: [0, 0], sx: [1.2, 0.88, 1.06], sy: [0.8, 1.14, 0.95], rot: [0, 0, 0, 0, 0], rotStep: 0.14)
        case .wiggle: Keys(y: [0, 0], sx: [1, 1, 1], sy: [1, 1, 1], rot: [-12, 10, -7, 4, 0], rotStep: 0.16)
        case .spin:   Keys(y: [-20, 0], sx: [1, 1, 1], sy: [1, 1, 1], rot: [90, 180, 270, 360, 360], rotStep: 0.18)
        }
    }
}

private struct Burst: Identifiable {
    let id = UUID()
    let glyph: String
    let angle = Double.random(in: 0..<(2 * .pi))
    let distance = Double.random(in: 90...190)
    let spin = Double.random(in: -180...180)
}

private struct BurstParticle: View {
    var burst: Burst
    @State private var p: CGFloat = 0

    var body: some View {
        Text(burst.glyph)
            .font(.system(size: 26))
            .scaleEffect(0.4 + 0.8 * p)
            .rotationEffect(.degrees(burst.spin * p))
            .offset(x: cos(burst.angle) * burst.distance * p, y: (sin(burst.angle) * burst.distance - 50) * p)
            .opacity(1 - p)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeOut(duration: 1)) { p = 1 } }
    }
}

// MARK: - Debug controls (like the web simulator's Mood / Time bar)

#if DEBUG
private struct DeskDebugMenu: View {
    @Environment(DisplayStore.self) private var display

    private static let hours: [(String, Double)] = [
        ("Dawn 6:00", 6), ("Morning 8:00", 8), ("Noon", 12), ("Afternoon 17:00", 17),
        ("Sunset 18:30", 18.5), ("Dusk 19:30", 19.5), ("Evening 21:00", 21), ("Night 23:00", 23),
    ]

    var body: some View {
        @Bindable var display = display
        Menu {
            Picker("Look", selection: $display.moodOverride) {
                Text("Auto").tag(WeatherMood?.none)
                ForEach(WeatherMood.allCases) { Text($0.title).tag(WeatherMood?.some($0)) }
            }
            Picker("Time", selection: $display.hourOverride) {
                Text("Live").tag(Double?.none)
                ForEach(Self.hours, id: \.1) { Text($0.0).tag(Double?.some($0.1)) }
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.body.weight(.semibold)).frame(width: 40, height: 40)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Debug: force look and time")
        .onChange(of: display.moodOverride) { _, m in
            // Same nudges as the web simulator: night looks jump to 23:00, day looks to daytime.
            guard let m else { return }
            let h = display.hour(at: .now)
            if m.isNightLook, !DisplayStore.isNight(h) { display.hourOverride = 23 }
            else if !m.isNightLook, h < 7 || h >= 20 { display.hourOverride = m == .sunny ? 13 : 10.5 }
        }
    }
}
#endif
