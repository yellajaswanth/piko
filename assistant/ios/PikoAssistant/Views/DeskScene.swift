import SwiftUI

/// The desk display's world, ported from the canvases in `web/index.html`:
/// a sky that follows the hour, sun/moon/stars/meteors, clouds, rolling hills,
/// and weather particles. Everything is a pure function of time so it can be
/// drawn statelessly from a `TimelineView`.
struct DeskSceneLayer: View {
    enum Layer { case back, front }

    var layer: Layer
    var hour: Double
    var mood: WeatherMood
    /// Fraction of the height where the hills start.
    var hillTop: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
            // With Reduce Motion the scene is a still frame (rain and snow hang in the air).
            let t = reduceMotion ? 4.0 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            Canvas { ctx, size in
                let p = DeskPainter(h: hour, m: mood, t: t, size: size, hillTop: size.height * hillTop)
                switch layer {
                case .back: p.paintBack(&ctx)
                case .front: p.paintFront(&ctx)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Colour helpers

struct RGB {
    var r, g, b: Double
    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF); g = Double((hex >> 8) & 0xFF); b = Double(hex & 0xFF)
    }
    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    func color(_ a: Double = 1) -> Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a) }
}

enum DeskSky {
    /// (hour, top, bottom) stops — the display's `SKY` table.
    static let stops: [(Double, UInt32, UInt32)] = [
        (0, 0x05051A, 0x160D2E), (4.8, 0x120C2E, 0x3B2552), (6, 0xD9744C, 0xF6B97A),
        (7.5, 0x5D9FE0, 0xBFE0F5), (12, 0x3B8BE0, 0xA6D2F5), (16.5, 0x5797D8, 0xCDE3F1),
        (18.2, 0xE4844A, 0xF8C27A), (19.4, 0x8F4870, 0xE2896A), (20.6, 0x272152, 0x4B3163),
        (22, 0x0A0A24, 0x1A1238), (24, 0x05051A, 0x160D2E),
    ]

    static func at(_ h: Double) -> (RGB, RGB) {
        for i in 0..<(stops.count - 1) {
            let (h0, t0, b0) = stops[i], (h1, t1, b1) = stops[i + 1]
            if h >= h0 && h < h1 {
                let k = (h - h0) / (h1 - h0)
                return (RGB(t0).mix(RGB(t1), k), RGB(b0).mix(RGB(b1), k))
            }
        }
        return (RGB(stops[0].1), RGB(stops[0].2))
    }

    /// 0 at night, 1 in full day, ramping over dawn and dusk.
    static func daylight(_ h: Double) -> Double {
        if h < 5 || h >= 21 { return 0 }
        if h < 7 { return (h - 5) / 2 }
        if h < 19 { return 1 }
        return (21 - h) / 2
    }

    static func tint(_ m: WeatherMood) -> (RGB, Double)? {
        switch m {
        case .rainy: (RGB(0x6F7A88), 0.6)
        case .stormy: (RGB(0x3F4656), 0.75)
        case .foggy: (RGB(0xB4BCC6), 0.65)
        case .cold: (RGB(0xA9BAD0), 0.35)
        case .windy: (RGB(0x9FB6CC), 0.15)
        default: nil
        }
    }

    /// Sky gradient for a given hour and mood (also used for the home glance).
    static func colors(h: Double, m: WeatherMood) -> (Color, Color) {
        var (top, bot) = at(h)
        if let tint = tint(m) {
            let (c, k0) = tint
            let k = k0 * (0.35 + 0.65 * daylight(h))
            top = top.mix(c, k); bot = bot.mix(c, k)
        }
        return (top.color(), bot.color())
    }
}

/// Deterministic 0…1 noise so particles need no stored state.
@inline(__always) func rnd(_ i: Int, _ salt: Int) -> Double {
    let x = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return x - floor(x)
}

@inline(__always) private func wrap(_ v: Double, _ span: Double) -> Double {
    let r = v.truncatingRemainder(dividingBy: span)
    return r < 0 ? r + span : r
}

// MARK: - Painter

struct DeskPainter {
    let h: Double
    let m: WeatherMood
    let t: Double
    let size: CGSize
    let hillTop: CGFloat

    private var W: Double { size.width }
    private var H: Double { size.height }
    private var d: Double { DeskSky.daylight(h) }
    private var cloudy: Bool { m == .rainy || m == .stormy || m == .foggy }

    // MARK: Back layer

    func paintBack(_ ctx: inout GraphicsContext) {
        let (top, bot) = DeskSky.colors(h: h, m: m)
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .linearGradient(Gradient(colors: [top, bot]), startPoint: .zero, endPoint: CGPoint(x: 0, y: H * 0.78)))
        stars(&ctx)
        sun(&ctx)
        moon(&ctx)
        meteors(&ctx)
        if m == .sunny || m == .pointing { sparkles(&ctx) }
        clouds(&ctx)
        if m == .stormy { lightning(&ctx) }
        hills(&ctx)
        if d < 0.3 && (m == .sleeping || m == .telescope) { fireflies(&ctx) }
    }

    private func stars(_ ctx: inout GraphicsContext) {
        let a = (1 - d) * (cloudy ? 0.25 : 1)
        guard a > 0.02 else { return }
        for i in 0..<120 {
            let x = rnd(i, 1) * W, y = rnd(i, 2) * H * 0.62, r = 0.5 + rnd(i, 3) * 1.3
            let tw = 0.55 + 0.45 * sin(t * (0.8 + 1.6 * rnd(i, 4)) + rnd(i, 5) * 7)
            ctx.fill(Path(ellipseIn: CGRect(center: CGPoint(x: x, y: y), rx: r, ry: r)),
                     with: .color(Color(red: 1, green: 1, blue: 0.94, opacity: a * tw)))
        }
    }

    private func sun(_ ctx: inout GraphicsContext) {
        guard h >= 5.5 && h <= 20.5 && !cloudy else { return }
        let p = (h - 5.5) / 15
        let c = CGPoint(x: W * (0.06 + 0.88 * p), y: H * 0.6 - sin(.pi * p) * H * 0.5)
        ctx.fill(Path(ellipseIn: CGRect(center: c, rx: 170, ry: 170)),
                 with: .radialGradient(Gradient(stops: [
                    .init(color: Color(red: 1, green: 0.94, blue: 0.67, opacity: 0.75), location: 0),
                    .init(color: Color(red: 1, green: 0.86, blue: 0.47, opacity: 0.25), location: 0.25),
                    .init(color: Color(red: 1, green: 0.78, blue: 0.39, opacity: 0), location: 1),
                 ]), center: c, startRadius: 0, endRadius: 170))
        if m == .sunny {
            var rays = ctx
            rays.translateBy(x: c.x, y: c.y)
            rays.rotate(by: .radians(t * 0.15))
            for i in 0..<12 {
                rays.rotate(by: .radians(.pi / 6))
                var ray = Path()
                ray.move(to: CGPoint(x: -8, y: 46)); ray.addLine(to: CGPoint(x: 8, y: 46))
                ray.addLine(to: CGPoint(x: 0, y: 150 + 22 * sin(t * 2 + Double(i))))
                rays.fill(ray, with: .color(Color(red: 1, green: 0.93, blue: 0.59, opacity: 0.16)))
            }
        }
        ctx.fill(Path(ellipseIn: CGRect(center: c, rx: 33, ry: 33)), with: .color(Color(hex: 0xFFF3B0)))
        ctx.fill(Path(ellipseIn: CGRect(center: c, rx: 28, ry: 28)), with: .color(Color(hex: 0xFFD84A)))
    }

    private func moon(_ ctx: inout GraphicsContext) {
        guard (h >= 19.5 || h < 6.5) && !(m == .stormy || m == .rainy) else { return }
        let p = (h >= 19.5 ? h - 19.5 : h + 4.5) / 11
        let c = CGPoint(x: W * (0.08 + 0.84 * p), y: H * 0.56 - sin(.pi * p) * H * 0.46)
        ctx.fill(Path(ellipseIn: CGRect(center: c, rx: 120, ry: 120)),
                 with: .radialGradient(Gradient(colors: [Color(red: 0.9, green: 0.92, blue: 1, opacity: 0.35), .clear]),
                                       center: c, startRadius: 0, endRadius: 120))
        var crescent = ctx
        var mask = Path(CGRect(x: c.x - 30, y: c.y - 30, width: 60, height: 60))
        mask.addEllipse(in: CGRect(center: CGPoint(x: c.x + 12, y: c.y - 8), rx: 23, ry: 23))
        crescent.clip(to: mask, style: FillStyle(eoFill: true))
        crescent.fill(Path(ellipseIn: CGRect(center: c, rx: 26, ry: 26)), with: .color(Color(hex: 0xF4EFD6)))
    }

    private func meteors(_ ctx: inout GraphicsContext) {
        let period: Double
        if m == .telescope { period = 1.4 } else if d < 0.2 && !cloudy { period = 7 } else { return }
        let slot = Int(floor(t / period))
        for s in [slot - 1, slot] {
            let start = Double(s) * period + rnd(s, 7) * period * 0.6
            let age = t - start
            guard age >= 0 && age < 0.9 else { continue }
            let k = age * 520, fade = 1 - age / 0.9
            let x = W * (0.3 + 0.7 * rnd(s, 8)) - k, y = H * (0.03 + 0.22 * rnd(s, 9)) + k * 0.55
            var trail = Path()
            trail.move(to: CGPoint(x: x, y: y)); trail.addLine(to: CGPoint(x: x + 100, y: y - 55))
            ctx.stroke(trail, with: .linearGradient(Gradient(colors: [.white.opacity(fade), .white.opacity(0)]),
                                                    startPoint: CGPoint(x: x, y: y), endPoint: CGPoint(x: x + 100, y: y - 55)),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }

    private func sparkles(_ ctx: inout GraphicsContext) {
        for i in 0..<14 {
            let a = max(0, sin(t * 1.6 + rnd(i, 30) * 7))
            guard a > 0.05 else { continue }
            let c = CGPoint(x: rnd(i, 31) * W, y: H * (0.05 + 0.55 * rnd(i, 32)))
            ctx.fill(Path.sparkle(center: c, r: (4 + 5 * rnd(i, 33)) * a),
                     with: .color(Color(red: 1, green: 0.98, blue: 0.86, opacity: a * 0.85)))
        }
    }

    private func clouds(_ ctx: inout GraphicsContext) {
        let count: Int = switch m {
        case .rainy, .stormy: 7
        case .foggy, .windy: 5
        case .cold: 4
        case .telescope: 0
        default: 2
        }
        let col: RGB = switch m {
        case .stormy: RGB(0x20242E).mix(RGB(0x565D6E), d)
        case .rainy: RGB(0x2A3040).mix(RGB(0x8E98A8), d)
        default: RGB(0x2C3350).mix(RGB(0xFFFFFF), d)
        }
        let speed = m == .windy ? 9.0 : 1.0
        let span = W + 420
        for i in 0..<count {
            let v = (6 + 10 * rnd(i, 40)) * speed
            let x = W + 210 - wrap(rnd(i, 41) * span + v * t, span)
            let y = H * (0.04 + 0.3 * rnd(i, 42))
            let s = (0.45 + 0.45 * rnd(i, 43)) * (cloudy ? 1.3 : 1)
            var p = Path()
            for (dx, dy, r) in [(0.0, 10.0, 38.0), (42, -14, 50), (92, -4, 42), (128, 14, 32), (62, 18, 40)] {
                p.addEllipse(in: CGRect(center: CGPoint(x: x + dx * s, y: y + dy * s), rx: r * s, ry: r * s))
            }
            ctx.fill(p, with: .color(col.color(cloudy ? 0.92 : 0.8)))
        }
    }

    /// Strike time within each 5 s slot, and how bright the flash still is.
    var flash: Double {
        guard m == .stormy else { return 0 }
        let slot = Int(floor(t / 5))
        for s in [slot, slot - 1] {
            let age = t - (Double(s) * 5 + rnd(s, 50) * 2)
            if age >= 0 { return max(0, 1 - age * 2.2) }
        }
        return 0
    }

    private func lightning(_ ctx: inout GraphicsContext) {
        let f = flash
        guard f > 0.4 else { return }
        let slot = Int(floor(t / 5))
        let s = t - (Double(slot) * 5 + rnd(slot, 50) * 2) >= 0 ? slot : slot - 1
        var x = W * (0.35 + 0.6 * rnd(s, 51)), y = H * 0.06
        var bolt = Path()
        bolt.move(to: CGPoint(x: x, y: y))
        var j = 0
        while y < H * 0.62 {
            x += (rnd(s * 31 + j, 52) - 0.5) * 60; y += 24 + 40 * rnd(s * 31 + j, 53); j += 1
            bolt.addLine(to: CGPoint(x: x, y: y))
        }
        var g = ctx
        g.addFilter(.shadow(color: Color(hex: 0xFFF6C0), radius: 12))
        g.stroke(bolt, with: .color(Color(red: 1, green: 1, blue: 0.86, opacity: f)), lineWidth: 3)
    }

    private func hills(_ ctx: inout GraphicsContext) {
        let hh = H - hillTop
        // The display's 1280×240 hill curves, stretched to the phone.
        let sx = W / 1280, sy = hh / 240
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * sx, y: hillTop + y * sy) }
        var far = Path()
        far.move(to: pt(0, 90))
        far.addCurve(to: pt(560, 80), control1: pt(180, 40), control2: pt(360, 40))
        far.addCurve(to: pt(1280, 60), control1: pt(760, 120), control2: pt(940, 130))
        far.addLine(to: pt(1280, 240)); far.addLine(to: pt(0, 240)); far.closeSubpath()
        var near = Path()
        near.move(to: pt(0, 150))
        near.addCurve(to: pt(640, 150), control1: pt(220, 100), control2: pt(420, 110))
        near.addCurve(to: pt(1280, 140), control1: pt(860, 190), control2: pt(1060, 190))
        near.addLine(to: pt(1280, 240)); near.addLine(to: pt(0, 240)); near.closeSubpath()

        var farC = RGB(0x13202A).mix(RGB(0x5F9A5C), d), nearC = RGB(0x0C161A).mix(RGB(0x4B8A4E), d)
        if let tint = DeskSky.tint(m) { let (c, k) = tint; farC = farC.mix(c, k * 0.35); nearC = nearC.mix(c, k * 0.25) }
        if m == .cold {
            farC = farC.mix(RGB(0xE8EEF6), 0.55 * (0.3 + 0.7 * d))
            nearC = nearC.mix(RGB(0xF3F6FB), 0.6 * (0.3 + 0.7 * d))
        }
        ctx.fill(far, with: .color(farC.color()))
        ctx.fill(near, with: .color(nearC.color()))
    }

    private func fireflies(_ ctx: inout GraphicsContext) {
        let hh = H - hillTop
        for i in 0..<12 {
            let sp = 0.5 + 0.9 * rnd(i, 60), ph = rnd(i, 61) * 7
            let x = rnd(i, 62) * W + sin(t * sp + ph) * 24
            let y = hillTop + hh * (0.05 + 0.55 * rnd(i, 63)) + cos(t * sp * 0.7 + ph) * 14
            let a = 0.4 + 0.6 * max(0, sin(t * 2 * sp + ph))
            let c = CGPoint(x: x, y: y)
            ctx.fill(Path(ellipseIn: CGRect(center: c, rx: 12, ry: 12)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.9, green: 1, blue: 0.55, opacity: a), .clear]),
                                           center: c, startRadius: 0, endRadius: 12))
        }
    }

    // MARK: Front layer

    func paintFront(_ ctx: inout GraphicsContext) {
        switch m {
        case .rainy, .stormy: rain(&ctx)
        case .cold: snow(&ctx)
        case .foggy: fog(&ctx)
        case .windy: wind(&ctx)
        default: break
        }
        let f = flash
        if f > 0 { ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 1, green: 1, blue: 0.92, opacity: f * 0.45))) }
    }

    private func rain(_ ctx: inout GraphicsContext) {
        let stormy = m == .stormy
        let slant = stormy ? 0.32 : 0.16, n = stormy ? 220 : 150
        var drops = Path()
        for i in 0..<n {
            let v = 650 + 400 * rnd(i, 70), len = 12 + 16 * rnd(i, 71)
            let y = wrap(rnd(i, 72) * H + v * t, H + 60) - 30
            let x = wrap(rnd(i, 73) * (W + 200) - v * slant * t, W + 200) - 50
            drops.move(to: CGPoint(x: x, y: y)); drops.addLine(to: CGPoint(x: x + len * slant, y: y - len))
        }
        ctx.stroke(drops, with: .color(Color(red: 0.78, green: 0.87, blue: 1, opacity: 0.55)),
                   style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        // Splashes on the hills
        var splash = Path()
        for i in 0..<22 {
            let k = wrap(t + rnd(i, 74) * 0.7, 0.7) / 0.35
            guard k < 1 else { continue }
            let c = CGPoint(x: rnd(i * 7 + Int(t / 0.7), 75) * W, y: hillTop + (H - hillTop) * (0.45 + 0.5 * rnd(i, 76)))
            var arc = Path()
            arc.addArc(center: .zero, radius: 1, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            splash.addPath(arc, transform: CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: 3 + k * 9, y: 1.2 + k * 3))
        }
        ctx.stroke(splash, with: .color(Color(red: 0.86, green: 0.92, blue: 1, opacity: 0.6)), lineWidth: 1.2)
    }

    private func snow(_ ctx: inout GraphicsContext) {
        var flakes = Path()
        for i in 0..<120 {
            let v = 30 + 50 * rnd(i, 80), r = 1.4 + 3 * rnd(i, 81), ph = rnd(i, 82) * 7
            let y = wrap(rnd(i, 83) * H + v * t, H + 20) - 10
            let x = wrap(rnd(i, 84) * W - cos(t + ph) * 22, W)
            flakes.addEllipse(in: CGRect(center: CGPoint(x: x, y: y), rx: r, ry: r))
        }
        ctx.fill(flakes, with: .color(.white.opacity(0.9)))
    }

    private func fog(_ ctx: inout GraphicsContext) {
        for i in 0..<12 {
            let rx = 180 + 160 * rnd(i, 90), ry = rx * (0.22 + 0.15 * rnd(i, 91))
            let v = (10 + 20 * rnd(i, 92)) * (rnd(i, 93) < 0.5 ? -1 : 1)
            let x = wrap(rnd(i, 94) * (W + 2 * rx) + v * t, W + 2 * rx) - rx
            let y = H * (0.35 + 0.65 * rnd(i, 95))
            let a = 0.35 + 0.3 * rnd(i, 96)
            var g = ctx
            g.translateBy(x: x, y: y)
            g.scaleBy(x: 1, y: ry / rx)
            g.fill(Path(ellipseIn: CGRect(center: .zero, rx: rx, ry: rx)),
                   with: .radialGradient(Gradient(colors: [Color(red: 0.88, green: 0.9, blue: 0.93, opacity: a), .clear]),
                                         center: .zero, startRadius: 0, endRadius: rx))
        }
    }

    private func wind(_ ctx: inout GraphicsContext) {
        for i in 0..<18 {
            let v = 500 + 400 * rnd(i, 100), len = 70 + 150 * rnd(i, 101)
            let x = W + 300 - wrap(rnd(i, 102) * (W + 600) + v * t, W + 600)
            let y = H * (0.05 + 0.9 * rnd(i, 103))
            var s = Path()
            s.move(to: CGPoint(x: x, y: y))
            s.addQuadCurve(to: CGPoint(x: x + len, y: y), control: CGPoint(x: x + len / 2, y: y - 10))
            ctx.stroke(s, with: .color(.white.opacity(0.15 + 0.25 * rnd(i, 104))), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
        let leafColors: [UInt32] = [0x7CB342, 0xE8A33D, 0xC76B2A, 0x9CCC65]
        for i in 0..<14 {
            let v = 300 + 250 * rnd(i, 110)
            let x = W + 100 - wrap(rnd(i, 111) * (W + 200) + v * t, W + 200)
            let y = H * (0.1 + 0.8 * rnd(i, 112)) + sin(t * 3 + rnd(i, 113) * 7) * 24
            var leaf = ctx
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .radians(rnd(i, 114) * 7 + (rnd(i, 115) - 0.5) * 12 * t))
            leaf.fill(Path(ellipseIn: CGRect(center: .zero, rx: 10, ry: 4.5)),
                      with: .color(Color(hex: leafColors[i % leafColors.count])))
            var vein = Path(); vein.move(to: CGPoint(x: -9, y: 0)); vein.addLine(to: CGPoint(x: 9, y: 0))
            leaf.stroke(vein, with: .color(.black.opacity(0.25)), lineWidth: 1)
        }
    }
}
