import SwiftUI

/// Weather outfits and props from the desk display's `pikoSVG()`, drawn in the same
/// SVG coordinates. `drawOutfit` is the full pose (idle); `drawWearables` is what Piko
/// keeps on while chatting — hats and scarves stay, hand-held props are put down.
extension PikoRenderer {

    func drawOutfit(_ pose: WeatherMood, _ c: inout GraphicsContext) {
        switch pose {
        case .sunny: drawSunglasses(&c)
        case .cold: drawBeanie(&c); drawCocoa(&c)
        case .windy: drawScarf(&c)
        case .sleeping: drawNightcap(&c, snoring: true, nightSky: true)
        case .telescope: drawTelescope(&c)
        case .foggy: drawLantern(&c)
        case .rainy, .stormy, .pointing: break   // puddle is drawn with the ground; finger with the arm
        }
    }

    func drawWearables(_ weather: WeatherMood, _ c: inout GraphicsContext) {
        switch weather {
        case .cold where mood != .sleeping: drawBeanie(&c)
        case .windy: drawScarf(&c)
        case .sunny where mood == .speaking || mood == .happy: drawSunglasses(&c)
        case .sleeping where mood != .sleeping: drawNightcap(&c, snoring: false)
        default: break
        }
    }

    // MARK: Hats & glasses

    func drawSunglasses(_ c: inout GraphicsContext) {
        var bar = Path()
        bar.move(to: CGPoint(x: 104, y: 207)); bar.addLine(to: CGPoint(x: 296, y: 207))
        c.stroke(bar, with: .color(Color(hex: 0x111111)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        let lens = Color(hex: 0x141414)
        for x in [112.0, 210.0] {
            c.fill(Path(roundedRect: CGRect(x: x, y: 200, width: 78, height: 46), cornerRadius: 15), with: .color(lens))
        }
        c.fill(Path(CGRect(x: 186, y: 206, width: 28, height: 9)), with: .color(lens))
        var glint = Path()
        for (x, y, dx, dy) in [(126.0, 222.0, 14.0, -12.0), (136, 232, 20, -18), (224, 222, 14, -12), (234, 232, 20, -18)] {
            glint.move(to: CGPoint(x: x, y: y)); glint.addLine(to: CGPoint(x: x + dx, y: y + dy))
        }
        c.stroke(glint, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
    }

    func drawBeanie(_ c: inout GraphicsContext) {
        var dome = Path()
        dome.move(to: CGPoint(x: 84, y: 186))
        dome.addQuadCurve(to: CGPoint(x: 200, y: 70), control: CGPoint(x: 86, y: 74))
        dome.addQuadCurve(to: CGPoint(x: 316, y: 186), control: CGPoint(x: 314, y: 74))
        dome.closeSubpath()
        outlined(&c, dome, Color(hex: 0x5B8FD6))

        var ribs = Path()
        for (x, y) in [(140.0, 90.0), (170, 78), (200, 74), (230, 78), (260, 90)] {
            ribs.move(to: CGPoint(x: x, y: y)); ribs.addLine(to: CGPoint(x: x, y: 170))
        }
        c.stroke(ribs, with: .color(Color(hex: 0x4A78BB)), style: StrokeStyle(lineWidth: 5, lineCap: .round))

        var cuff = Path()
        cuff.move(to: CGPoint(x: 74, y: 172))
        cuff.addQuadCurve(to: CGPoint(x: 326, y: 172), control: CGPoint(x: 200, y: 146))
        cuff.addLine(to: CGPoint(x: 326, y: 202))
        cuff.addQuadCurve(to: CGPoint(x: 74, y: 202), control: CGPoint(x: 200, y: 178))
        cuff.closeSubpath()
        outlined(&c, cuff, Color(hex: 0xEEF1F6))
        outlined(&c, Path(ellipseIn: CGRect(center: CGPoint(x: 200, y: 64), rx: 27, ry: 27)), Color(hex: 0xF8F7F2))
    }

    func drawNightcap(_ c: inout GraphicsContext, snoring: Bool, nightSky: Bool = false) {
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

        guard snoring else { return }
        for i in 0..<3 {
            let phase = (t / 3 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let size = 26 + 14 * phase
            var z = c
            // Pale z's against the night sky, purple ones on the light chat stage.
            z.opacity = nightSky ? min(1, phase * 5) * (1 - phase) : 1 - phase
            z.draw(Text(i == 2 ? "Z" : "z").font(.system(size: size, weight: .heavy, design: .rounded))
                    .foregroundStyle(nightSky ? Color(hex: 0xC9D4FF) : Color(hex: 0x7166D8)),
                   at: CGPoint(x: 330 + 40 * phase, y: 100 - (nightSky ? 80 : 60) * phase))
        }
    }

    // MARK: Cold — cocoa

    func drawCocoa(_ c: inout GraphicsContext) {
        // Steam curls rise and fade
        for (i, x) in [190.0, 210.0].enumerated() {
            let k = ((t + Double(i) * 1.2) / 2.4).truncatingRemainder(dividingBy: 1)
            let alpha = k < 0.3 ? k / 0.3 * 0.75 : 0.75 * (1 - (k - 0.3) / 0.7)
            let dy = 8 - 34 * k
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: 296 + dy))
            steam.addQuadCurve(to: CGPoint(x: x, y: 276 + dy), control: CGPoint(x: x - 8, y: 286 + dy))
            steam.addQuadCurve(to: CGPoint(x: x, y: 256 + dy), control: CGPoint(x: x + 8, y: 266 + dy))
            c.stroke(steam, with: .color(.white.opacity(alpha)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        var handle = Path()
        handle.move(to: CGPoint(x: 236, y: 316))
        handle.addQuadCurve(to: CGPoint(x: 266, y: 334), control: CGPoint(x: 266, y: 316))
        handle.addQuadCurve(to: CGPoint(x: 236, y: 352), control: CGPoint(x: 266, y: 352))
        c.stroke(handle, with: .color(Self.line), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        c.stroke(handle, with: .color(Color(hex: 0xF08F7D)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        outlined(&c, Path(roundedRect: CGRect(x: 160, y: 298, width: 80, height: 70), cornerRadius: 13), Color(hex: 0xF08F7D))
        var flake = Path()
        flake.move(to: CGPoint(x: 200, y: 316)); flake.addLine(to: CGPoint(x: 200, y: 348))
        flake.move(to: CGPoint(x: 186, y: 324)); flake.addLine(to: CGPoint(x: 214, y: 340))
        flake.move(to: CGPoint(x: 186, y: 340)); flake.addLine(to: CGPoint(x: 214, y: 324))
        c.stroke(flake, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        arm(&c, at: CGPoint(x: 96, y: 276), angle: 38, length: 80)
        arm(&c, at: CGPoint(x: 304, y: 276), angle: 142, length: 80)
        for x in [160.0, 240.0] { furEllipse(&c, CGRect(center: CGPoint(x: x, y: 330), rx: 17, ry: 17)) }
    }

    // MARK: Windy — scarf

    func drawScarf(_ c: inout GraphicsContext) {
        let red = Color(hex: 0xE2574C), cream = Color(hex: 0xF6D4A0)
        // Tail flaps around the knot (CSS: rotate(-5…6°) skewY(-3…4°), .35s alternate)
        let k = Double(wave(0.7))
        var tail = c
        tail.translateBy(x: 92, y: 292)
        tail.rotate(by: .degrees(-5 + 11 * k))
        tail.concatenate(CGAffineTransform(a: 1, b: tan((-3 + 7 * k) * .pi / 180), c: 0, d: 1, tx: 0, ty: 0))
        tail.translateBy(x: -92, y: -292)

        var cloth = Path()
        cloth.move(to: CGPoint(x: 96, y: 282))
        cloth.addCurve(to: CGPoint(x: -46, y: 276), control1: CGPoint(x: 50, y: 266), control2: CGPoint(x: 10, y: 300))
        cloth.addLine(to: CGPoint(x: -50, y: 302))
        cloth.addCurve(to: CGPoint(x: 98, y: 306), control1: CGPoint(x: 10, y: 326), control2: CGPoint(x: 50, y: 296))
        cloth.closeSubpath()
        outlined(&tail, cloth, red, lineWidth: 5)
        var fringe = Path()
        for (x, y, dx, dy) in [(-46.0, 276.0, -14.0, -4.0), (-48, 289, -16, 0), (-50, 302, -14, 4)] {
            fringe.move(to: CGPoint(x: x, y: y)); fringe.addLine(to: CGPoint(x: x + dx, y: y + dy))
        }
        tail.stroke(fringe, with: .color(Self.line), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        var tailStripes = Path()
        tailStripes.move(to: CGPoint(x: 40, y: 285)); tailStripes.addLine(to: CGPoint(x: 46, y: 307))
        tailStripes.move(to: CGPoint(x: 10, y: 290)); tailStripes.addLine(to: CGPoint(x: 14, y: 312))
        tail.stroke(tailStripes, with: .color(cream), style: StrokeStyle(lineWidth: 5, lineCap: .round))

        var band = Path()
        band.move(to: CGPoint(x: 84, y: 270))
        band.addQuadCurve(to: CGPoint(x: 316, y: 270), control: CGPoint(x: 200, y: 304))
        band.addLine(to: CGPoint(x: 312, y: 294))
        band.addQuadCurve(to: CGPoint(x: 88, y: 294), control: CGPoint(x: 200, y: 330))
        band.closeSubpath()
        outlined(&c, band, red, lineWidth: 5)
        var stripes = Path()
        for (x, dx) in [(130.0, 4.0), (200, 0), (270, -4)] {
            let y: CGFloat = x == 200 ? 296 : 288
            stripes.move(to: CGPoint(x: x, y: y)); stripes.addLine(to: CGPoint(x: x + dx, y: y + (x == 200 ? 22 : 20)))
        }
        c.stroke(stripes, with: .color(cream), style: StrokeStyle(lineWidth: 5, lineCap: .round))
    }

    // MARK: Night — telescope

    func drawTelescope(_ c: inout GraphicsContext) {
        var scope = c
        scope.translateBy(x: 296, y: 236)
        scope.rotate(by: .degrees(-38))
        outlined(&scope, Path(roundedRect: CGRect(x: -44, y: -12, width: 22, height: 24), cornerRadius: 5), Color(hex: 0x2C375E), lineWidth: 5)
        outlined(&scope, Path(roundedRect: CGRect(x: -26, y: -17, width: 120, height: 34), cornerRadius: 8), Color(hex: 0x3F4F86), lineWidth: 5)
        outlined(&scope, Path(roundedRect: CGRect(x: 88, y: -23, width: 56, height: 46), cornerRadius: 9), Color(hex: 0x5C70B5), lineWidth: 5)
        scope.fill(Path(CGRect(x: 20, y: -17, width: 10, height: 34)), with: .color(Color(hex: 0xD9A64A)))
        scope.fill(Path(CGRect(x: 100, y: -23, width: 9, height: 46)), with: .color(Color(hex: 0xD9A64A)))
        let lens = Path(ellipseIn: CGRect(center: CGPoint(x: 144, y: 0), rx: 6, ry: 21))
        scope.fill(lens, with: .color(Color(hex: 0xBFE3FF)))
        scope.stroke(lens, with: .color(Self.line), lineWidth: 4)

        furEllipse(&c, CGRect(center: CGPoint(x: 318, y: 222), rx: 19, ry: 19))

        // "!" — swings from its base
        let k = Double(wave(1.2))
        var bang = c
        bang.translateBy(x: 96, y: 114)
        bang.rotate(by: .degrees(-8 + 16 * k))
        bang.translateBy(x: -96, y: -114 - 4 * k)
        var stroke = Path()
        stroke.move(to: CGPoint(x: 84, y: 52)); stroke.addLine(to: CGPoint(x: 94, y: 92))
        bang.stroke(stroke, with: .color(Color(hex: 0xFFD23F)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        bang.fill(Path(ellipseIn: CGRect(center: CGPoint(x: 99, y: 108), rx: 6, ry: 6)), with: .color(Color(hex: 0xFFD23F)))
    }

    // MARK: Foggy — lantern

    func drawLantern(_ c: inout GraphicsContext) {
        // Flicker keyframes: 0 .85 · 30% .65 · 55% 1 · 70% .75 · 100% .85
        let u = (t / 1.7).truncatingRemainder(dividingBy: 1)
        let keys: [(Double, Double)] = [(0, 0.85), (0.3, 0.65), (0.55, 1), (0.7, 0.75), (1, 0.85)]
        var glow = 0.85
        for i in 0..<(keys.count - 1) where u >= keys[i].0 && u <= keys[i + 1].0 {
            let f = (u - keys[i].0) / (keys[i + 1].0 - keys[i].0)
            glow = keys[i].1 + (keys[i + 1].1 - keys[i].1) * f
        }
        let center = CGPoint(x: 378, y: 352)
        c.fill(Path(ellipseIn: CGRect(center: center, rx: 86, ry: 86)),
               with: .radialGradient(Gradient(colors: [Color(hex: 0xFFE9A0).opacity(0.85 * glow), Color(hex: 0xFFC94A).opacity(0)]),
                                     center: center, startRadius: 0, endRadius: 86))
        var handle = Path()
        handle.move(to: CGPoint(x: 362, y: 318))
        handle.addQuadCurve(to: CGPoint(x: 394, y: 318), control: CGPoint(x: 378, y: 296))
        c.stroke(handle, with: .color(Self.line), lineWidth: 5)
        let metal = Color(hex: 0x4B3A2A)
        outlined(&c, Path(roundedRect: CGRect(x: 360, y: 318, width: 36, height: 12), cornerRadius: 4), metal, lineWidth: 4)
        outlined(&c, Path(roundedRect: CGRect(x: 356, y: 330, width: 44, height: 50), cornerRadius: 9), Color(hex: 0xFFD66B), lineWidth: 5)
        var flame = Path()
        flame.move(to: CGPoint(x: 378, y: 366))
        flame.addQuadCurve(to: CGPoint(x: 378, y: 342), control: CGPoint(x: 370, y: 356))
        flame.addQuadCurve(to: CGPoint(x: 378, y: 366), control: CGPoint(x: 386, y: 356))
        c.fill(flame, with: .color(Color(hex: 0xFF8A3D)))
        outlined(&c, Path(roundedRect: CGRect(x: 360, y: 380, width: 36, height: 10), cornerRadius: 4), metal, lineWidth: 4)
        furEllipse(&c, CGRect(center: CGPoint(x: 378, y: 306), rx: 17, ry: 17))
    }
}
