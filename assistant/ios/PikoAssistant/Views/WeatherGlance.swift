import SwiftUI

/// Compact glass pill on the home stage — "68° Sunny · San Francisco" — that opens Desk.
/// The icon sits on a little swatch of the desk display's current sky.
struct WeatherGlance: View {
    @Environment(DisplayStore.self) private var display
    var onTap: () -> Void

    var body: some View {
        let now = display.now
        let s = display.summary(at: now)
        let h = display.hour(at: now)
        let (top, bottom) = DeskSky.colors(h: h, m: display.look(at: now))

        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: s.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.footnote.weight(.semibold))
                    .frame(width: 26, height: 26)
                    .background(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom), in: .circle)
                    .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                Text(s.temp)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("\(s.label) · \(DisplayStore.city)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.leading, 5).padding(.trailing, 12)
            .frame(minHeight: 36)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.temp) \(s.label) in \(DisplayStore.city)")
        .accessibilityHint("Opens the desk display")
        .accessibilityAddTraits(.isButton)
    }
}
