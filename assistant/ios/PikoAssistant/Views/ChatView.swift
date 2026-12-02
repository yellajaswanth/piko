import SwiftUI

struct ChatView: View {
    @Environment(ChatStore.self) private var store
    var conversation: Conversation
    var onRouteTap: (Message) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                ForEach(conversation.messages) { m in
                    switch m.role {
                    case .user: UserBubble(message: m)
                    case .piko: PikoReply(message: m, onRouteTap: { onRouteTap(m) })
                    }
                }
                if store.mood == .thinking {
                    ThinkingRow().transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .defaultScrollAnchor(.bottom)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.03)],
                             startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - User

struct UserBubble: View {
    var message: Message

    var body: some View {
        HStack {
            Spacer(minLength: 56)
            VStack(alignment: .trailing, spacing: 6) {
                if !message.attachments.isEmpty {
                    HStack {
                        ForEach(message.attachments, id: \.self) { a in
                            Image(systemName: a)
                                .font(.title2)
                                .frame(width: 64, height: 64)
                                .background(.thinMaterial, in: .rect(cornerRadius: 14))
                        }
                    }
                }
                Text(message.text)
                    .font(.body)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(Color(.secondarySystemBackground).opacity(0.85), in: .rect(cornerRadius: 22))
                    .textSelection(.enabled)
            }
        }
    }
}

// MARK: - Piko

struct PikoReply: View {
    @Environment(ChatStore.self) private var store
    var message: Message
    var onRouteTap: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MarkdownText(source: message.text, streaming: message.isStreaming)

            if let action = message.action, !message.isStreaming {
                ConfirmationCard(action: action,
                                 onConfirm: { store.resolve(action: message.id, confirmed: true) },
                                 onCancel: { store.resolve(action: message.id, confirmed: false) })
            }

            if !message.isStreaming {
                HStack(spacing: 4) {
                    if let r = message.route { RouteChip(route: r, action: onRouteTap) }
                    Spacer()
                    iconButton(copied ? "checkmark" : "doc.on.doc", "Copy") {
                        UIPasteboard.general.string = message.text
                        copied = true
                    }
                    iconButton(message.feedback == .up ? "hand.thumbsup.fill" : "hand.thumbsup", "Good reply") {
                        store.setFeedback(message.feedback == .up ? nil : .up, for: message.id)
                    }
                    iconButton(message.feedback == .down ? "hand.thumbsdown.fill" : "hand.thumbsdown", "Bad reply") {
                        store.setFeedback(message.feedback == .down ? nil : .down, for: message.id)
                    }
                    iconButton("speaker.wave.2", "Read aloud") {}
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.25), value: message.isStreaming)
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// `tier · model · N redactions` — tap for "why was this routed here?" (DESIGN.md §3.5)
struct RouteChip: View {
    var route: RouteInfo
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: route.tier.symbol).foregroundStyle(Theme.tierColor(route.tier))
                Text(route.tier.rawValue).fontWeight(.semibold)
                Text("·").foregroundStyle(.tertiary)
                Text(route.isOnDevice ? "On-device" : route.model)
                if !route.redactions.isEmpty {
                    Text("·").foregroundStyle(.tertiary)
                    Image(systemName: "eye.slash")
                    Text("\(route.redactions.count)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Routed \(route.tier.rawValue) to \(route.model). Tap for details.")
    }
}

struct ThinkingRow: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield")
                .symbolEffect(.pulse)
                .foregroundStyle(Theme.amber)
            Text("Checking for personal details on your iPhone…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Confirmation card (writes to Calendar / Reminders)

struct ConfirmationCard: View {
    var action: PendingAction
    var onConfirm: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(spacing: 0) {
                    Text("DEC").font(.caption2.weight(.bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 2).background(.red)
                    Text("3").font(.title2.weight(.semibold)).frame(maxHeight: .infinity)
                }
                .frame(width: 46, height: 50)
                .background(Color(.systemBackground))
                .clipShape(.rect(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(action.kind.rawValue.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text(action.title).font(.headline)
                    Text("\(action.when) · \(action.detail)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }

            switch action.status {
            case .pending:
                HStack(spacing: 10) {
                    Button("Not now", action: onCancel)
                        .buttonStyle(.glass)
                        .tint(.primary)
                        .frame(maxWidth: .infinity)
                    Button("Add to Calendar", action: onConfirm)
                        .buttonStyle(.glassProminent)
                        .tint(Theme.amber)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
            case .confirmed:
                Label("Added to your calendar", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.green)
            case .cancelled:
                Label("Nothing was changed", systemImage: "xmark.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .animation(.spring, value: action.status)
    }
}

// MARK: - Tiny Markdown renderer (paragraphs, bullets, code blocks, inline styles)

struct MarkdownText: View {
    var source: String
    var streaming: Bool

    private enum Block: Hashable { case text(String), bullet(String), code(String, String) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let blocks = Self.parse(source)
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                let last = i == blocks.count - 1
                switch b {
                case .text(let s):
                    inline(s, cursor: streaming && last)
                case .bullet(let s):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Theme.amber).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
                        inline(s, cursor: streaming && last)
                    }
                case .code(let lang, let code):
                    CodeBlock(language: lang, code: code)
                }
            }
            if source.isEmpty && streaming {
                StreamingDot()
            }
        }
    }

    private func inline(_ s: String, cursor: Bool) -> some View {
        let attr = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
        return Text("\(Text(attr))\(Text(cursor ? " ●" : "").foregroundStyle(Theme.amber))")
            .font(.body)
            .lineSpacing(3)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private static func parse(_ s: String) -> [Block] {
        var blocks: [Block] = []
        var para: [String] = []
        var inCode = false, lang = "", code: [String] = []
        func flush() { if !para.isEmpty { blocks.append(.text(para.joined(separator: "\n"))); para = [] } }

        for line in s.components(separatedBy: "\n") {
            if line.hasPrefix("```") {
                if inCode { blocks.append(.code(lang, code.joined(separator: "\n"))); code = []; inCode = false }
                else { flush(); inCode = true; lang = String(line.dropFirst(3)) }
                continue
            }
            if inCode { code.append(line); continue }
            if line.hasPrefix("- ") { flush(); blocks.append(.bullet(String(line.dropFirst(2)))); continue }
            if line.trimmingCharacters(in: .whitespaces).isEmpty { flush(); continue }
            para.append(line)
        }
        if inCode { blocks.append(.code(lang, code.joined(separator: "\n"))) }
        flush()
        return blocks
    }
}

struct CodeBlock: View {
    var language: String
    var code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language).font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = code; copied = true
                }
                .font(.caption)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            Divider()
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .padding(12)
                    .textSelection(.enabled)
            }
        }
        .background(Color(.secondarySystemBackground).opacity(0.9), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.5)))
    }
}

struct StreamingDot: View {
    @State private var on = false
    var body: some View {
        Circle().fill(Theme.amber).frame(width: 10, height: 10)
            .scaleEffect(on ? 1 : 0.5).opacity(on ? 1 : 0.4)
            .onAppear { withAnimation(.easeInOut(duration: 0.5).repeatForever()) { on = true } }
    }
}
