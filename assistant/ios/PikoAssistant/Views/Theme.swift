import SwiftUI

enum Theme {
    static let star = Color(hex: 0xFFD23F)
    static let amber = Color(hex: 0xF4B40A)
    static let fur = Color(hex: 0xA0642F)
    static let ink = Color(hex: 0x3A2210)

    /// Two soft colors per mood for the living background behind Piko.
    static func moodColors(_ m: PikoMood, dark: Bool) -> (Color, Color, Color) {
        switch (m, dark) {
        case (.idle, false):      (Color(hex: 0xFFE7C2), Color(hex: 0xFFD1DC), Color(hex: 0xFFF6E8))
        case (.idle, true):       (Color(hex: 0x3B2A5C), Color(hex: 0x2A3A66), Color(hex: 0x14121F))
        case (.listening, false): (Color(hex: 0xC9E9FF), Color(hex: 0xFFE7C2), Color(hex: 0xF2F8FF))
        case (.listening, true):  (Color(hex: 0x1E4A72), Color(hex: 0x3B2A5C), Color(hex: 0x0F1520))
        case (.thinking, false):  (Color(hex: 0xE3D7FF), Color(hex: 0xFFF0B3), Color(hex: 0xF7F3FF))
        case (.thinking, true):   (Color(hex: 0x4A3488), Color(hex: 0x6B5320), Color(hex: 0x15111F))
        case (.speaking, false):  (Color(hex: 0xFFE6A8), Color(hex: 0xFFD1C2), Color(hex: 0xFFF8EA))
        case (.speaking, true):   (Color(hex: 0x6B4A1E), Color(hex: 0x5C2A3E), Color(hex: 0x1A1210))
        case (.happy, false):     (Color(hex: 0xFFF0A0), Color(hex: 0xFFC8D8), Color(hex: 0xFFFBEA))
        case (.happy, true):      (Color(hex: 0x6E5A12), Color(hex: 0x6A2A4E), Color(hex: 0x1C1608))
        case (.sleeping, _):      (Color(hex: 0x2C2860), Color(hex: 0x1B2A4E), Color(hex: 0x0C0B18))
        case (.confused, false):  (Color(hex: 0xE2E6EE), Color(hex: 0xFFE3C2), Color(hex: 0xF6F7FA))
        case (.confused, true):   (Color(hex: 0x353B48), Color(hex: 0x4A3A26), Color(hex: 0x121418))
        }
    }

    static func tierColor(_ t: PrivacyTier) -> Color {
        switch t {
        case .private:  Color(hex: 0x34A853)
        case .personal: Color(hex: 0x4F7DF3)
        case .public:   Color(hex: 0x9A8C7A)
        }
    }
}

/// Slow-drifting color blobs that take on Piko's mood — the "room" Piko lives in.
struct StageBackground: View {
    var mood: PikoMood
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let (a, b, base) = Theme.moodColors(mood, dark: scheme == .dark)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
            let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
                let w = size.width, h = size.height
                let blobs: [(Color, CGFloat, CGFloat, CGFloat)] = [
                    (a, 0.25 + 0.08 * sin(t * 0.21), 0.22 + 0.05 * cos(t * 0.17), 0.85),
                    (b, 0.80 + 0.07 * cos(t * 0.19), 0.38 + 0.06 * sin(t * 0.23), 0.75),
                    (a, 0.55 + 0.10 * sin(t * 0.13), 0.85 + 0.04 * cos(t * 0.29), 0.70),
                ]
                ctx.addFilter(.blur(radius: 60))
                for (c, x, y, r) in blobs {
                    let center = CGPoint(x: w * x, y: h * y)
                    let rad = w * r * 0.7
                    ctx.fill(Path(ellipseIn: CGRect(center: center, rx: rad, ry: rad)),
                             with: .radialGradient(Gradient(colors: [c, c.opacity(0)]), center: center, startRadius: 0, endRadius: rad))
                }
                if mood == .sleeping || scheme == .dark {
                    // a few stars
                    for i in 0..<28 {
                        let sx = CGFloat((i * 7919) % 1000) / 1000 * w
                        let sy = CGFloat((i * 104729) % 1000) / 1000 * h * 0.6
                        let tw = 0.35 + 0.35 * sin(t * 1.3 + Double(i))
                        ctx.fill(Path(ellipseIn: CGRect(center: CGPoint(x: sx, y: sy), rx: 1.4, ry: 1.4)), with: .color(.white.opacity(tw)))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.9), value: mood)
    }
}

/// Little rounded speech bubble with a tail pointing down at Piko.
struct SpeechBubble: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 20))
            .overlay(alignment: .bottom) {
                Triangle()
                    .fill(.regularMaterial)
                    .frame(width: 18, height: 10)
                    .offset(y: 9)
            }
    }

    nonisolated struct Triangle: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.minX, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
                p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
                p.closeSubpath()
            }
        }
    }
}
