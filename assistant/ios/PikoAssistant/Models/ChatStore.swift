import SwiftUI
import Observation

@Observable
final class ChatStore {
    var conversations: [Conversation]
    var currentID: Conversation.ID?
    var mood: PikoMood = .idle
    /// One-line speech bubble above Piko on the stage.
    var bubble: String? = "Hi! I'm Piko. What are we doing today?"
    var draftTier: PrivacyTier? = nil   // nil = let Piko decide

    private let provider: ChatProvider
    private var moodReset: Task<Void, Never>?

    init(provider: ChatProvider = DemoProvider()) {
        self.provider = provider
        self.conversations = SampleData.conversations
    }

    var current: Conversation? {
        get { conversations.first { $0.id == currentID } }
        set {
            guard let newValue, let i = conversations.firstIndex(where: { $0.id == newValue.id }) else { return }
            conversations[i] = newValue
        }
    }

    var isBusy: Bool { mood == .thinking || mood == .speaking }

    func newChat() {
        currentID = nil
        setMood(.idle)
        bubble = SampleData.greetings.randomElement()
    }

    func open(_ c: Conversation) {
        currentID = c.id
        setMood(.idle)
    }

    func delete(_ c: Conversation) {
        conversations.removeAll { $0.id == c.id }
        if currentID == c.id { currentID = nil }
    }

    func togglePin(_ c: Conversation) {
        guard let i = conversations.firstIndex(where: { $0.id == c.id }) else { return }
        conversations[i].pinned.toggle()
    }

    func userIsTyping(_ typing: Bool) {
        guard !isBusy else { return }
        setMood(typing ? .listening : .idle)
    }

    /// `extraLines` lets the stage mix in weather lines from the desk display.
    func poke(extraLines: [String] = []) {
        guard !isBusy else { return }
        setMood(.happy, for: .seconds(1.4))
        bubble = (SampleData.pokeLines + extraLines).randomElement()
    }

    // MARK: Sending

    func send(_ text: String, attachments: [String] = []) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }

        if currentID == nil {
            let c = Conversation(title: Self.title(from: trimmed), updated: .now, messages: [])
            conversations.insert(c, at: 0)
            currentID = c.id
        }
        guard let cid = currentID else { return }

        append(Message(role: .user, text: trimmed, attachments: attachments), to: cid)
        bubble = nil
        setMood(.thinking)

        Task {
            var route = await provider.route(for: trimmed)
            if let forced = draftTier { route.tier = forced }

            var reply = Message(role: .piko, text: "", route: route, isStreaming: true)
            if trimmed.lowercased().contains("dentist") || trimmed.lowercased().contains("calendar") {
                reply.action = PendingAction(kind: .calendarEvent, title: "Dentist",
                                             detail: "Dr. Patel · 45 min", when: "Thu, Dec 3 · 3:30 PM")
            }
            append(reply, to: cid)
            setMood(.speaking)

            for await chunk in provider.stream(prompt: trimmed, route: route) {
                update(reply.id, in: cid) { $0.text += chunk }
            }
            update(reply.id, in: cid) { $0.isStreaming = false }
            setMood(.happy, for: .seconds(1.6))
        }
    }

    func stop() {
        guard let cid = currentID else { return }
        if let i = conversations.firstIndex(where: { $0.id == cid }) {
            for j in conversations[i].messages.indices { conversations[i].messages[j].isStreaming = false }
        }
        setMood(.idle)
    }

    func setFeedback(_ f: Message.Feedback?, for messageID: Message.ID) {
        guard let cid = currentID else { return }
        update(messageID, in: cid) { $0.feedback = f }
        if f == .up { setMood(.happy, for: .seconds(1.4)) }
        if f == .down { setMood(.confused, for: .seconds(1.4)) }
    }

    func resolve(action messageID: Message.ID, confirmed: Bool) {
        guard let cid = currentID else { return }
        update(messageID, in: cid) { $0.action?.status = confirmed ? .confirmed : .cancelled }
        setMood(confirmed ? .happy : .idle, for: .seconds(1.4))
    }

    func reroute(_ messageID: Message.ID, to tier: PrivacyTier) {
        guard let cid = currentID else { return }
        update(messageID, in: cid) {
            $0.route?.tier = tier
            if tier == .private { $0.route?.model = "Apple Foundation Model"; $0.route?.provider = "Apple"; $0.route?.redactions = [] }
        }
    }

    // MARK: Helpers

    func setMood(_ m: PikoMood, for duration: Duration? = nil) {
        moodReset?.cancel()
        withAnimation(.spring(duration: 0.45, bounce: 0.35)) { mood = m }
        guard let duration else { return }
        moodReset = Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.5)) { self.mood = .idle }
        }
    }

    private func append(_ m: Message, to cid: Conversation.ID) {
        guard let i = conversations.firstIndex(where: { $0.id == cid }) else { return }
        conversations[i].messages.append(m)
        conversations[i].updated = .now
    }

    private func update(_ mid: Message.ID, in cid: Conversation.ID, _ change: (inout Message) -> Void) {
        guard let i = conversations.firstIndex(where: { $0.id == cid }),
              let j = conversations[i].messages.firstIndex(where: { $0.id == mid }) else { return }
        change(&conversations[i].messages[j])
    }

    private static func title(from text: String) -> String {
        let words = text.split(separator: " ").prefix(5).joined(separator: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

enum SampleData {
    static let greetings = [
        "Hi! I'm Piko. What are we doing today?",
        "Ready for an adventure? ✨",
        "Ask me anything — I keep secrets on your phone.",
    ]
    static let pokeLines = ["Hehe, that tickles!", "Boop!", "✨ Hi again!", "I'm awake, I'm awake!"]

    static let suggestions: [(icon: String, text: String)] = [
        ("calendar", "When am I free for the dentist?"),
        ("envelope", "Draft an email to Sarah about Saturday"),
        ("sparkles", "What can I see in the sky tonight?"),
        ("chevron.left.forwardslash.chevron.right", "Show me some Swift code"),
    ]

    static var conversations: [Conversation] {
        let cal = Calendar.current
        func ago(_ days: Int, _ hours: Int = 0) -> Date {
            cal.date(byAdding: .hour, value: -(days * 24 + hours), to: .now)!
        }
        return [
            Conversation(title: "Geminids viewing plan", updated: ago(0, 2), messages: [
                Message(role: .user, text: "When do the Geminids peak?"),
                Message(role: .piko, text: "They peak on the night of **Dec 13–14**. Best after midnight, away from city lights. 🌠",
                        route: RouteInfo(tier: .public, model: "Claude Haiku 5.5", provider: "Anthropic", redactions: [],
                                         reasons: ["Nothing personal detected"], latencyMs: 540, costCents: 0.02)),
            ], pinned: true),
            Conversation(title: "Pi-hole blocking too much", updated: ago(0, 6), messages: [
                Message(role: .user, text: "My Pi-hole is blocking a shopping site, how do I allowlist it?"),
                Message(role: .piko, text: "Open the admin page → **Domains** → add it to the allowlist. Want the exact steps?",
                        route: RouteInfo(tier: .public, model: "Claude Haiku 5.5", provider: "Anthropic", redactions: [],
                                         reasons: ["Nothing personal detected"], latencyMs: 610, costCents: 0.03)),
            ]),
            Conversation(title: "Reply to landlord", updated: ago(1), messages: [
                Message(role: .user, text: "Help me reply to my landlord about the heater"),
                Message(role: .piko, text: "Here's a polite, firm draft that asks for a repair date…",
                        route: RouteInfo(tier: .personal, model: "Claude Sonnet 5.5", provider: "Anthropic",
                                         redactions: [.init(placeholder: "[PERSON_1]", kind: "Name"), .init(placeholder: "[ADDRESS_1]", kind: "Address")],
                                         reasons: ["Contains a name and address"], latencyMs: 1300, costCents: 0.4)),
            ]),
            Conversation(title: "Weekly groceries", updated: ago(3), messages: [
                Message(role: .user, text: "Make me a grocery list for the week"),
                Message(role: .piko, text: "Here's a simple list built around 4 dinners…",
                        route: RouteInfo(tier: .private, model: "Apple Foundation Model", provider: "Apple", redactions: [],
                                         reasons: ["On-device is enough"], latencyMs: 380, costCents: 0)),
            ]),
            Conversation(title: "Explain contextual bandits", updated: ago(9), messages: [
                Message(role: .user, text: "Explain contextual bandits like I'm five"),
                Message(role: .piko, text: "Imagine a row of candy machines…",
                        route: RouteInfo(tier: .public, model: "GPT-5.5", provider: "OpenAI", redactions: [],
                                         reasons: ["Explanation task"], latencyMs: 900, costCents: 0.2)),
            ]),
        ]
    }
}
