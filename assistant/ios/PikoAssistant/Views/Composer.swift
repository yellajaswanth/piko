import SwiftUI

struct Composer: View {
    @Environment(ChatStore.self) private var store
    @Binding var text: String
    var onVoice: () -> Void

    @FocusState private var focused: Bool
    @State private var attachments: [String] = []

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(attachments, id: \.self) { a in
                            Image(systemName: a)
                                .font(.title3)
                                .frame(width: 54, height: 54)
                                .glassEffect(.regular, in: .rect(cornerRadius: 12))
                                .overlay(alignment: .topTrailing) {
                                    Button { attachments.removeAll { $0 == a } } label: {
                                        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .offset(x: 6, y: -6)
                                }
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 6)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            GlassEffectContainer(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    Menu {
                        Button("Camera", systemImage: "camera") { add("camera.fill") }
                        Button("Photos", systemImage: "photo.on.rectangle") { add("photo.fill") }
                        Button("Files", systemImage: "doc") { add("doc.text.fill") }
                    } label: {
                        Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 48, height: 48)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .tint(.primary)
                    .accessibilityLabel("Add photo or file")

                    HStack(alignment: .bottom, spacing: 6) {
                        TextField("Ask Piko anything…", text: $text, axis: .vertical)
                            .lineLimit(1...6)
                            .focused($focused)
                            .padding(.leading, 18)
                            .padding(.vertical, 13)
                            .submitLabel(.send)
                            .onSubmit(send)

                        trailingButton
                            .padding(5)
                    }
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
        }
        .onChange(of: focused) { _, f in store.userIsTyping(f) }
        .onChange(of: text) { _, t in if focused { store.userIsTyping(true) } }
        .animation(.spring(duration: 0.3), value: attachments)
        .animation(.spring(duration: 0.3), value: canSend)
    }

    @ViewBuilder private var trailingButton: some View {
        if store.isBusy {
            Button { store.stop() } label: {
                Image(systemName: "stop.fill").font(.callout.weight(.bold)).frame(width: 38, height: 38)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.primary)
            .accessibilityLabel("Stop")
        } else if canSend {
            Button(action: send) {
                Image(systemName: "arrow.up").font(.body.weight(.bold)).frame(width: 38, height: 38)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(Theme.amber)
            .accessibilityLabel("Send")
            .transition(.scale.combined(with: .opacity))
        } else {
            Button(action: onVoice) {
                Image(systemName: "waveform").font(.body.weight(.bold)).frame(width: 38, height: 38)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(Theme.ink)
            .accessibilityLabel("Talk to Piko")
            .transition(.scale.combined(with: .opacity))
        }
    }

    private func add(_ symbol: String) {
        if !attachments.contains(symbol) { attachments.append(symbol) }
    }

    private func send() {
        guard canSend else { return }
        store.send(text, attachments: attachments)
        text = ""
        attachments = []
        focused = false
    }
}
