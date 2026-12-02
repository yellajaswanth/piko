import SwiftUI

/// Piko, drawn as vectors — a SwiftUI port of the mascot in `web/index.html`.
/// The face, arms and accessories change with `mood`; `TimelineView` drives
/// blinking, bobbing, talking and the thinking glow.
struct PikoView: View {
    var mood: PikoMood
    /// Where Piko is looking, -1...1 on each axis.
    var look: CGPoint = .zero
    /// Draws the ground shadow. Off for the small avatar.
    var showsShadow = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                PikoRenderer(mood: mood, t: reduceMotion ? 0 : t, look: look, showsShadow: showsShadow)
                    .draw(in: &ctx, size: size)
            }
        }
        .aspectRatio(400 / 380, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Piko, \(mood.caption)")
    }
}

// MARK: - Renderer

private struct PikoRenderer {
    let mood: PikoMood
    let t: Double
    let look: CGPoint
    let showsShadow: Bool

    // Palette (matches web/index.html)
    static let line = Color(hex: 0x3A2210)
    static let sw: CGFloat = 6
    static let furStops: [Gradient.Stop] = [
        .init(color: Color(hex: 0xC99055), location: 0),
        .init(color: Color(hex: 0xA0642F), location: 0.6),
        .init(color: Color(hex: 0x7B4820), location: 1),
    ]
    static let starStops: [Gradient.Stop] = [
        .init(color: Color(hex: 0xFFF6B8), location: 0),
        .init(color: Color(hex: 0xFFDB45), location: 0.55),
        .init(color: Color(hex: 0xF3B40A), location: 1),
    ]

    // MARK: Pose

    private enum Eyes { case open, happy, squint, sleep, wide }
    private enum Mouth { case smile, o(CGFloat), sleepy, wavy }

    private var eyes: Eyes {
        switch mood {
        case .idle, .speaking, .thinking: isBlinking ? .sleep : .open
        case .listening: isBlinking ? .sleep : .wide
        case .happy: .happy
        case .sleeping: .sleep
        case .confused: .squint
        }
    }

    private var mouth: Mouth {
        switch mood {
        case .idle, .happy: return .smile
        case .listening: return .o(0.35)
        case .thinking, .confused: return .wavy
        case .sleeping: return .sleepy
        case .speaking:
            // Syllable-ish rhythm: two sines that drift in and out of phase.
            let v = (sin(t * 13) + sin(t * 7.3)) / 2
            return v > 0.55 ? .smile : .o(CGFloat(0.35 + 0.65 * max(0, v + 0.4)))
        }
    }

    /// Arm angles in degrees (left, right). 90 points straight down.
    private var arms: (CGFloat, CGFloat) {
        switch mood {
        case .idle: (128, 52)
        case .listening: (135, 45)
        case .thinking: (128, -62 + 4 * sin(t * 2))
        case .speaking: (128 + 6 * sin(t * 3), 18 + 22 * sin(t * 4.2))
        case .happy: (215 + 10 * sin(t * 12), -35 - 10 * sin(t * 12))
        case .sleeping: (118, 62)
        case .confused: (140, 25)
        }
    }

    private var isBlinking: Bool {
        let cycle = t.truncatingRemainder(dividingBy: 4.2)
        return cycle > 4.05 || (mood == .listening && cycle > 1.9 && cycle < 2.0)
    }

    private var bob: CGFloat {
        switch mood {
        case .happy: -abs(sin(t * 6)) * 14
        case .sleeping: sin(t * 1.2) * 3
        case .listening: sin(t * 3) * 2
        default: sin(t * 2.2) * 4
        }
    }

    private var tilt: Angle {
        switch mood {
        case .listening: .degrees(-4)
        case .thinking: .degrees(3 + sin(t * 1.5))
        case .confused: .degrees(-7)
        default: .zero
        }
    }

    // MARK: Draw

    func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let s = min(size.width / 400, size.height / 380)
        ctx.translateBy(x: (size.width - 400 * s) / 2, y: (size.height - 380 * s) / 2)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 0, y: -40)   // logical box: x 0…400, y 40…420

        if showsShadow { drawShadow(&ctx) }

        var c = ctx
        c.translateBy(x: 200, y: 392 + bob)
        c.rotate(by: tilt)
        c.translateBy(x: -200, y: -392)

        let sitting = mood == .sleeping

        // Arms behind the body
        let (la, ra) = arms
        arm(&c, at: CGPoint(x: 100, y: 268), angle: la)
        arm(&c, at: CGPoint(x: 300, y: 268), angle: ra)

        if !sitting {
            for x in [150.0, 250.0] { furEllipse(&c, CGRect(center: CGPoint(x: x, y: 372), rx: 42, ry: 26)) }
        }

        // Tuft
        var tuft = Path()
        tuft.move(to: CGPoint(x: 168, y: 122))
        for p in [(176, 90), (190, 112), (200, 80), (212, 112), (226, 92), (232, 122)] { tuft.addLine(to: CGPoint(x: p.0, y: p.1)) }
        tuft.closeSubpath()
        fur(&c, tuft, bounds: CGRect(x: 168, y: 80, width: 64, height: 42))

        // Ears (perk up while listening)
        let perk: CGFloat = mood == .listening ? -8 : (mood == .sleeping ? 4 : 0)
        let wiggle = mood == .listening ? sin(t * 9) * 2 : 0
        for (x, ix, dir) in [(116.0, 108.0, -1.0), (284.0, 292.0, 1.0)] {
            let cy = 132 + perk + wiggle * dir
            furEllipse(&c, CGRect(center: CGPoint(x: x + dir * abs(perk) * 0.4, y: cy), rx: 43, ry: 43))
            c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: ix + dir * abs(perk) * 0.4, y: cy - 6), rx: 23, ry: 23)),
                   with: .color(Color(hex: 0xF3BD80)))
        }

        // Body
        furEllipse(&c, CGRect(center: CGPoint(x: 200, y: 238), rx: 125, ry: 129))
        var hl = c
        hl.translateBy(x: 160, y: 160); hl.rotate(by: .degrees(-24))
        hl.fill(Path(ellipseIn: CGRect(center: .zero, rx: 46, ry: 26)), with: .color(.white.opacity(0.08)))

        drawStar(&c)
        drawFace(&c)

        if sitting { drawSittingFeet(&c) }
        drawAccessories(&c)
    }

    private func drawShadow(_ ctx: inout GraphicsContext) {
        let squash = 1 + bob / 60
        ctx.fill(Path(ellipseIn: CGRect(center: CGPoint(x: 200, y: 400), rx: 128 * squash, ry: 14 * squash)),
                 with: .color(.black.opacity(0.18)))
    }

    private func drawStar(_ c: inout GraphicsContext) {
        let center = CGPoint(x: 200, y: 322)
        if mood == .thinking || mood == .speaking || mood == .happy {
            let pulse = mood == .thinking ? 0.6 + 0.4 * sin(t * 5) : 0.45
            let r = 56 + 8 * pulse
            c.fill(Path(ellipseIn: CGRect(center: center, rx: r, ry: r)),
                   with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF2A0).opacity(0.95 * pulse), Color(hex: 0xFFD23F).opacity(0)]),
                                         center: center, startRadius: 0, endRadius: r))
        }
        let spin = mood == .thinking ? Angle.degrees(t * 90) : .zero
        let star = Path.star(center: center, outer: 37, inner: 17, rotation: spin)
        c.fill(star, with: .radialGradient(Gradient(stops: Self.starStops),
                                           center: CGPoint(x: center.x - 4, y: center.y - 4), startRadius: 0, endRadius: 48))
        c.stroke(star, with: .color(Color(hex: 0xE1A400)), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
        if mood == .sleeping {
            c.fill(star, with: .color(Color(hex: 0x3A2210).opacity(0.25)))
        }
    }

    private func drawFace(_ c: inout GraphicsContext) {
        let blushAlpha = mood == .happy ? 0.85 : 0.6
        for x in [110.0, 290.0] {
            c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: x, y: 262), rx: 19, ry: 11)),
                   with: .color(Color(hex: 0xFF8FA3).opacity(blushAlpha)))
        }
        c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: 200, y: 258), rx: 38, ry: 27)), with: .color(Color(hex: 0xE2AA6C)))

        drawEyes(&c)
        drawMouth(&c)

        c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: 200, y: 243), rx: 11, ry: 7.5)), with: .color(Self.line))
        c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: 197, y: 241), rx: 3.5, ry: 2)), with: .color(.white.opacity(0.6)))
    }

    private func drawEyes(_ c: inout GraphicsContext) {
        let stroke = StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
        var gaze = CGPoint(x: look.x * 6, y: look.y * 5)
        if mood == .thinking { gaze = CGPoint(x: 5 + 2 * sin(t), y: -6) }

        switch eyes {
        case .open, .wide:
            let r: CGFloat = eyes == .wide ? 24 : 21
            for x in [150.0, 250.0] {
                let e = CGPoint(x: x + gaze.x, y: 222 + gaze.y)
                c.fill(Path(ellipseIn: CGRect(center: e, rx: r, ry: r)), with: .color(Color(hex: 0x1C100A)))
                c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: e.x + 7, y: e.y - 9), rx: 8, ry: 8)), with: .color(.white))
                c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: e.x - 7, y: e.y + 9), rx: 3.6, ry: 3.6)), with: .color(.white))
                c.fill(Path.sparkle(center: CGPoint(x: e.x + 9, y: e.y + 9), r: 7), with: .color(.white.opacity(0.9)))
            }
        case .happy:
            for x in [150.0, 250.0] {
                var p = Path()
                p.move(to: CGPoint(x: x - 17, y: 228)); p.addQuadCurve(to: CGPoint(x: x + 17, y: 228), control: CGPoint(x: x, y: 204))
                c.stroke(p, with: .color(Self.line), style: stroke)
            }
        case .squint:
            var p = Path()
            p.move(to: CGPoint(x: 136, y: 210)); p.addLine(to: CGPoint(x: 162, y: 222)); p.addLine(to: CGPoint(x: 136, y: 234))
            p.move(to: CGPoint(x: 264, y: 210)); p.addLine(to: CGPoint(x: 238, y: 222)); p.addLine(to: CGPoint(x: 264, y: 234))
            c.stroke(p, with: .color(Self.line), style: stroke)
        case .sleep:
            for x in [150.0, 250.0] {
                var p = Path()
                p.move(to: CGPoint(x: x - 17, y: 220)); p.addQuadCurve(to: CGPoint(x: x + 17, y: 220), control: CGPoint(x: x, y: 236))
                c.stroke(p, with: .color(Self.line), style: stroke)
            }
        }
    }

    private func drawMouth(_ c: inout GraphicsContext) {
        let red = Color(hex: 0xC8323C)
        switch mouth {
        case .smile:
            var p = Path()
            p.move(to: CGPoint(x: 182, y: 257))
            p.addQuadCurve(to: CGPoint(x: 218, y: 257), control: CGPoint(x: 200, y: 292))
            p.addQuadCurve(to: CGPoint(x: 182, y: 257), control: CGPoint(x: 200, y: 265))
            p.closeSubpath()
            c.fill(p, with: .color(red))
            c.stroke(p, with: .color(Self.line), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            var tongue = Path()
            tongue.move(to: CGPoint(x: 191, y: 276))
            tongue.addQuadCurve(to: CGPoint(x: 209, y: 276), control: CGPoint(x: 200, y: 268))
            tongue.addQuadCurve(to: CGPoint(x: 191, y: 276), control: CGPoint(x: 200, y: 284))
            c.fill(tongue, with: .color(Color(hex: 0xFF8590)))
        case .o(let open):
            let p = Path(ellipseIn: CGRect(center: CGPoint(x: 200, y: 264 + 2 * open), rx: 7 + 3 * open, ry: 4 + 9 * open))
            c.fill(p, with: .color(red))
            c.stroke(p, with: .color(Self.line), lineWidth: 4)
        case .sleepy:
            var p = Path()
            p.move(to: CGPoint(x: 191, y: 262)); p.addQuadCurve(to: CGPoint(x: 209, y: 262), control: CGPoint(x: 200, y: 270))
            c.stroke(p, with: .color(Self.line), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        case .wavy:
            var p = Path()
            p.move(to: CGPoint(x: 184, y: 266))
            p.addQuadCurve(to: CGPoint(x: 200, y: 266), control: CGPoint(x: 192, y: 258))
            p.addQuadCurve(to: CGPoint(x: 216, y: 266), control: CGPoint(x: 208, y: 274))
            c.stroke(p, with: .color(Self.line), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    private func drawSittingFeet(_ c: inout GraphicsContext) {
        let pad = Color(hex: 0xF2C08A)
        for x in [138.0, 262.0] {
            furEllipse(&c, CGRect(center: CGPoint(x: x, y: 358), rx: 40, ry: 34))
            c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: x, y: 364), rx: 20, ry: 16)), with: .color(pad))
            for dx in [-16.0, 0, 16] {
                let dy: CGFloat = dx == 0 ? 335 : 340
                c.fill(Path(ellipseIn: CGRect(center: CGPoint(x: x + dx, y: dy), rx: 6, ry: 6)), with: .color(pad))
            }
        }
    }

    private func drawAccessories(_ c: inout GraphicsContext) {
        switch mood {
        case .sleeping:
            var cap = Path()
            cap.move(to: CGPoint(x: 86, y: 182))
            cap.addQuadCurve(to: CGPoint(x: 214, y: 64), control: CGPoint(x: 100, y: 66))
            cap.addQuadCurve(to: CGPoint(x: 356, y: 150), control: CGPoint(x: 306, y: 64))
            cap.addQuadCurve(to: CGPoint(x: 316, y: 182), control: CGPoint(x: 320, y: 130))
            cap.closeSubpath()
            outlined(&c, cap, Color(hex: 0x7166D8))
            for (x, y, r) in [(150.0, 117.0, 10.0), (250.0, 101.0, 7.0), (300.0, 133.0, 7.0)] {
                c.fill(Path.sparkle(center: CGPoint(x: x, y: y), r: r), with: .color(Color(hex: 0xFFE27A)))
            }
            var band = Path()
            band.move(to: CGPoint(x: 76, y: 170))
            band.addQuadCurve(to: CGPoint(x: 324, y: 170), control: CGPoint(x: 200, y: 144))
            band.addLine(to: CGPoint(x: 324, y: 198))
            band.addQuadCurve(to: CGPoint(x: 76, y: 198), control: CGPoint(x: 200, y: 172))
            band.closeSubpath()
            outlined(&c, band, Color(hex: 0xF4F1FF))
            outlined(&c, Path(ellipseIn: CGRect(center: CGPoint(x: 358, y: 156), rx: 23, ry: 23)), Color(hex: 0xF4F1FF))
            for i in 0..<3 {
                let phase = (t / 3 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let size = 26 + 14 * phase
                c.opacity = 1 - phase
                c.draw(Text(i == 2 ? "Z" : "z").font(.system(size: size, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x7166D8)),
                       at: CGPoint(x: 330 + 40 * phase, y: 100 - 60 * phase))
            }
            c.opacity = 1

        case .thinking:
            for i in 0..<3 {
                let phase = sin(t * 4 - Double(i) * 0.7)
                let r = 7 + CGFloat(i) * 3 + 2 * phase
                let p = CGPoint(x: 312 + CGFloat(i) * 24, y: 104 - CGFloat(i) * 26)
                c.fill(Path(ellipseIn: CGRect(center: p, rx: r, ry: r)), with: .color(Color(hex: 0xFFD23F).opacity(0.6 + 0.4 * phase)))
            }

        case .confused:
            let wobble = Angle.degrees(10 * sin(t * 3))
            var q = c
            q.translateBy(x: 318, y: 86); q.rotate(by: wobble)
            q.draw(Text("?").font(.system(size: 64, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0xFFD23F)), at: .zero)

        case .happy:
            for i in 0..<4 {
                let a = Double(i) * .pi / 2 + t * 1.5
                let p = CGPoint(x: 200 + cos(a) * 175, y: 220 + sin(a) * 140)
                c.fill(Path.sparkle(center: p, r: 12 + 4 * sin(t * 6 + Double(i))), with: .color(Color(hex: 0xFFD23F)))
            }

        case .listening:
            // Sound-wave arcs next to the right ear
            for i in 0..<3 {
                let phase = (t * 1.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                var arc = Path()
                arc.addArc(center: CGPoint(x: 300, y: 128), radius: 52 + 26 * phase,
                           startAngle: .degrees(-50), endAngle: .degrees(20), clockwise: false)
                c.stroke(arc, with: .color(Color(hex: 0xFFD23F).opacity(1 - phase)),
                         style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }

        default: break
        }
    }

    // MARK: Primitives

    private func arm(_ ctx: inout GraphicsContext, at p: CGPoint, angle: CGFloat, length: CGFloat = 86) {
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .degrees(angle))
        let rect = CGRect(x: -14, y: -21, width: length, height: 42)
        fur(&c, Path(roundedRect: rect, cornerRadius: 21), bounds: rect)
    }

    private func furEllipse(_ c: inout GraphicsContext, _ rect: CGRect) {
        fur(&c, Path(ellipseIn: rect), bounds: rect)
    }

    /// Fill with the fur gradient (highlight up-left, like the SVG's objectBoundingBox gradient) and outline.
    private func fur(_ c: inout GraphicsContext, _ path: Path, bounds b: CGRect) {
        let center = CGPoint(x: b.minX + b.width * 0.4, y: b.minY + b.height * 0.32)
        c.fill(path, with: .radialGradient(Gradient(stops: Self.furStops), center: center,
                                           startRadius: 0, endRadius: max(b.width, b.height) * 0.78))
        c.stroke(path, with: .color(Self.line), style: StrokeStyle(lineWidth: Self.sw, lineJoin: .round))
    }

    private func outlined(_ c: inout GraphicsContext, _ path: Path, _ color: Color) {
        c.fill(path, with: .color(color))
        c.stroke(path, with: .color(Self.line), style: StrokeStyle(lineWidth: Self.sw, lineJoin: .round))
    }
}

// MARK: - Helpers

extension CGRect {
    init(center: CGPoint, rx: CGFloat, ry: CGFloat) {
        self.init(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)
    }
}

extension Path {
    static func star(center: CGPoint, outer: CGFloat, inner: CGFloat, rotation: Angle = .zero) -> Path {
        var p = Path()
        for i in 0..<10 {
            let a = -Double.pi / 2 + Double(i) * .pi / 5 + rotation.radians
            let r = i.isMultiple(of: 2) ? outer : inner
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }

    /// Four-point twinkle.
    static func sparkle(center c: CGPoint, r: CGFloat) -> Path {
        var p = Path()
        let k = r * 0.28
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        return p
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

#Preview("Moods") {
    ScrollView {
        LazyVGrid(columns: [GridItem(), GridItem()]) {
            ForEach(PikoMood.allCases) { m in
                VStack {
                    PikoView(mood: m).frame(height: 160)
                    Text(m.rawValue).font(.caption)
                }
            }
        }.padding()
    }
}
