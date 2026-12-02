import SwiftUI

/// Full-screen voice mode: you talk to Piko, not to a waveform.
/// Demo loop: listening (live transcript) → thinking → speaking (captions) → listening.
struct VoiceModeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var mood: PikoMood = .listening
    @State private var heard = ""
    @State private var said = ""
    @State private var muted = false
    @State private var level: CGFloat = 0
    @State private var loop: Task<Void, Never>?

    private let script: [(String, String)] = [
        ("What's the weather like tomorrow?",
         "Tomorrow looks sunny and 64°, so shades on! A light breeze in the afternoon."),
        ("Remind me to water the plants",
         "Okay! I'll remind you tomorrow at 9 am — I'll show you the reminder before I save it."),
    ]

    var body: some View {
        ZStack {
            StageBackground(mood: mood)

            VStack(spacing: 0) {
                HStack {
                    Label("On-device", systemImage: "lock.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .glassEffect(.regular, in: .capsule)
                        .foregroundStyle(.green)
                    Spacer()
                }
                .padding(.horizontal, 20)

                Spacer()

                ZStack {
                    ForEach(0..<3) { i in
                        Circle()
                            .stroke(Theme.star.opacity(0.35 - Double(i) * 0.1), lineWidth: 2)
                            .scaleEffect(1 + level * (0.15 + CGFloat(i) * 0.12))
                    }
                    .frame(width: 280, height: 280)
                    .opacity(mood == .listening || mood == .speaking ? 1 : 0)

                    PikoView(mood: muted ? .sleeping : mood)
                        .frame(width: 300)
                }

                Text(muted ? "Muted" : mood.caption)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .contentTransition(.opacity)
                    .padding(.top, 8)

                Text(mood == .speaking || mood == .happy ? said : heard)
                    .font(.system(.title3, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(mood == .speaking ? .primary : .secondary)
                    .frame(minHeight: 110, alignment: .top)
                    .padding(.horizontal, 32)
                    .padding(.top, 12)

                Spacer()

                GlassEffectContainer(spacing: 24) {
                    HStack(spacing: 24) {
                        control(muted ? "mic.slash.fill" : "mic.fill", muted ? "Unmute" : "Mute") { muted.toggle() }
                        control("captions.bubble", "Show transcript") {}
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.title2.weight(.bold)).frame(width: 72, height: 72)
                        }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.circle)
                        .tint(.red)
                        .accessibilityLabel("End voice chat")
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .onAppear { loop = Task { await runDemo() } }
        .onDisappear { loop?.cancel() }
        .animation(.spring(duration: 0.5, bounce: 0.3), value: mood)
    }

    private func control(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2.weight(.semibold)).frame(width: 64, height: 64)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(.primary)
        .accessibilityLabel(label)
    }

    private func runDemo() async {
        var i = 0
        while !Task.isCancelled {
            let (q, a) = script[i % script.count]
            mood = .listening; heard = ""; said = ""
            try? await Task.sleep(for: .seconds(0.8))
            for w in q.split(separator: " ") {
                while muted { try? await Task.sleep(for: .milliseconds(200)) }
                heard += (heard.isEmpty ? "" : " ") + w
                withAnimation(.easeOut(duration: 0.15)) { level = .random(in: 0.4...1) }
                try? await Task.sleep(for: .milliseconds(260))
            }
            withAnimation { level = 0 }
            mood = .thinking
            try? await Task.sleep(for: .seconds(1.1))
            mood = .speaking
            for w in a.split(separator: " ") {
                said += (said.isEmpty ? "" : " ") + w
                withAnimation(.easeOut(duration: 0.15)) { level = .random(in: 0.2...0.7) }
                try? await Task.sleep(for: .milliseconds(230))
            }
            withAnimation { level = 0 }
            mood = .happy
            try? await Task.sleep(for: .seconds(2.2))
            i += 1
        }
    }
}
