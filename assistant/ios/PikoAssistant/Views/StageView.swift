import SwiftUI

/// The "home" of a new chat: Piko takes centre stage, says hello and offers ideas.
struct StageView: View {
    @Environment(ChatStore.self) private var store
    @Environment(DisplayStore.self) private var display
    var ns: Namespace.ID
    var onSuggestion: (String) -> Void
    var onDesk: () -> Void = {}

    @State private var look: CGPoint = .zero

    var body: some View {
        let ambient = display.look(at: display.now)
        VStack(spacing: 0) {
            WeatherGlance(onTap: onDesk)
                .padding(.top, 6)

            Spacer(minLength: 8)

            if let line = store.bubble {
                SpeechBubble(text: line)
                    .id(line)
                    .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    .padding(.bottom, 14)
            }

            PikoView(mood: store.mood, weather: ambient, look: look)
                .matchedGeometryEffect(id: "piko", in: ns)
                .frame(maxWidth: 300)
                .padding(.horizontal, 40)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            look = CGPoint(x: max(-1, min(1, v.translation.width / 80)),
                                           y: max(-1, min(1, v.translation.height / 80)))
                        }
                        .onEnded { v in
                            withAnimation(.spring) { look = .zero }
                            if abs(v.translation.width) < 6, abs(v.translation.height) < 6 { store.poke(extraLines: ambient.lines) }
                        }
                )
                .sensoryFeedback(.impact(weight: .light), trigger: store.bubble)

            Text(greeting)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .padding(.top, 8)
            Text("Private by default. I only use the cloud when I have to.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.top, 2)

            Spacer(minLength: 12)

            suggestions
        }
        .animation(.spring(duration: 0.4, bounce: 0.4), value: store.bubble)
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning ☀️"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening 🌙"
        default: "Up late? ✨"
        }
    }

    private var suggestions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(SampleData.suggestions, id: \.text) { s in
                    Button {
                        onSuggestion(s.text)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: s.icon).font(.body.weight(.semibold)).foregroundStyle(Theme.amber)
                            Text(s.text)
                                .font(.subheadline.weight(.medium))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2, reservesSpace: true)
                        }
                        .frame(width: 150, alignment: .leading)
                        .padding(14)
                        .contentShape(.rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollClipDisabled()
    }
}
