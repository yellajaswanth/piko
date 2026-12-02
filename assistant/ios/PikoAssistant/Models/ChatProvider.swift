import Foundation

/// The seam the router plugs into later (DESIGN.md §4). The UI only talks to this.
protocol ChatProvider {
    /// Decide where a prompt goes. The real version runs the classifier + privacy filter + bandit.
    func route(for prompt: String) async -> RouteInfo
    /// Stream the reply as text chunks.
    func stream(prompt: String, route: RouteInfo) -> AsyncStream<String>
}

/// Canned replies so the UI can be explored before any model is wired up.
struct DemoProvider: ChatProvider {

    func route(for prompt: String) async -> RouteInfo {
        try? await Task.sleep(for: .milliseconds(650))
        let p = prompt.lowercased()

        if p.contains("calendar") || p.contains("meeting") || p.contains("remind") || p.contains("dentist") {
            return RouteInfo(
                tier: .private, model: "Apple Foundation Model", provider: "Apple",
                redactions: [],
                reasons: ["Mentions your calendar", "Calendar results are at least Personal", "On-device model can handle this"],
                latencyMs: 420, costCents: 0)
        }
        if p.contains("email") || p.contains("mom") || p.contains("@") || p.contains("sarah") {
            return RouteInfo(
                tier: .personal, model: "Claude Sonnet 5.5", provider: "Anthropic",
                redactions: [.init(placeholder: "[PERSON_1]", kind: "Name"),
                             .init(placeholder: "[EMAIL_1]", kind: "Email")],
                reasons: ["Contains a name and an email address", "Writing task — cloud model scores higher", "2 details swapped for placeholders"],
                latencyMs: 1380, costCents: 0.42)
        }
        return RouteInfo(
            tier: .public, model: "Claude Haiku 5.5", provider: "Anthropic",
            redactions: [],
            reasons: ["Nothing personal detected", "General knowledge question", "Fastest model with good scores for this task"],
            latencyMs: 610, costCents: 0.03)
    }

    func stream(prompt: String, route: RouteInfo) -> AsyncStream<String> {
        let reply = Self.reply(for: prompt)
        return AsyncStream { continuation in
            let task = Task {
                // Split on spaces but keep them, so Markdown survives partial rendering.
                var buffer = ""
                for ch in reply {
                    buffer.append(ch)
                    if ch == " " || ch == "\n" {
                        continuation.yield(buffer)
                        buffer = ""
                        try? await Task.sleep(for: .milliseconds(Int.random(in: 18...45)))
                    }
                }
                if !buffer.isEmpty { continuation.yield(buffer) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func reply(for prompt: String) -> String {
        let p = prompt.lowercased()
        if p.contains("calendar") || p.contains("dentist") || p.contains("remind") {
            return "You're free **Thursday after 3 pm**. I can put the dentist there — I'll ask before I touch your calendar."
        }
        if p.contains("email") || p.contains("sarah") {
            return """
            Here's a draft:

            **Subject:** Saturday plans

            Hi Sarah — are we still on for the farmers market on Saturday? I can pick you up around 9. Let me know!

            Want it shorter or more formal?
            """
        }
        if p.contains("star") || p.contains("meteor") || p.contains("sky") {
            return """
            Tonight's a good one! 🔭

            - **Moon:** waxing crescent, sets around 10 pm, so the sky gets dark early
            - **Look for:** Jupiter, bright in the east after sunset
            - **Bonus:** the Geminids peak in about two weeks — up to 120 meteors an hour

            Want me to remind you on the peak night?
            """
        }
        if p.contains("code") || p.contains("swift") {
            return """
            Sure! A tiny SwiftUI view that bounces me:

            ```swift
            struct Bouncy: View {
                @State private var up = false
                var body: some View {
                    Text("Piko ✨")
                        .offset(y: up ? -12 : 0)
                        .animation(.spring.repeatForever(), value: up)
                        .onAppear { up = true }
                }
            }
            ```
            """
        }
        return "Ooh, good question! I'm running on demo replies right now, so I can't really answer yet — but once a model is wired up, this is where my answer streams in. ✨"
    }
}
