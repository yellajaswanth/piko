import SwiftUI

/// Home. One scroll that answers "what matters today?" — written by Piko, on this iPhone.
struct TodayView: View {
    @Environment(LifeStore.self) private var life
    @Environment(DisplayStore.self) private var display
    @Binding var tab: AppTab
    @State private var deskMode = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    brief
                    rings
                    SectionTitle(title: "Up next")
                    timeline
                    SectionTitle(title: "Check in")
                    checkIn
                    SectionTitle(title: "While you were away")
                    awayDigest
                    SectionTitle(title: "Tonight")
                    tonight
                    caughtUp
                }
                .padding(.bottom, 24)
            }
            .background(PageBackground())
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .fullScreenCover(isPresented: $deskMode) { DeskView().environment(display) }
    }

    // MARK: Header

    private var header: some View {
        PageHeader(eyebrow: Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()), title: greeting) {
            PikoView(mood: .idle, weather: display.dayLook, showsShadow: false)
                .frame(width: 76, height: 72)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    // MARK: Piko's brief

    private var brief: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    WeatherGlance(onTap: { deskMode = true })
                    Spacer()
                }
                Text("A light evening. **Leg day at 6** — go for the squat PR. Then **miso salmon**, and **20 minutes** to finish the multi-head attention section before reading group Thursday.")
                    .font(.system(.title3, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                PrivacyNote(tier: .private, text: "Written on this iPhone from your calendar, plans and notes")
            }
        }
    }

    // MARK: Rings

    private var rings: some View {
        Button { tab = .life } label: {
            Card {
                HStack(spacing: 20) {
                    DayRings(size: 124, lineWidth: 9)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Domain.allCases) { d in
                            HStack(spacing: 8) {
                                Circle().fill(d.color).frame(width: 8, height: 8)
                                Text(d.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(life.ringCaption(d)).font(.subheadline).foregroundStyle(.secondary)
                                    .monospacedDigit().contentTransition(.numericText())
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Timeline

    private struct Slot: Identifiable {
        let id = UUID()
        var time: String, title: String, detail: String, domain: Domain?, symbol: String
    }

    private var slots: [Slot] {
        let next = life.reading.first
        return [
            Slot(time: "6:00", title: "Leg day", detail: "Squat 5×5 · aim for 235 lb · 55 min", domain: .move, symbol: Domain.move.symbol),
            Slot(time: "7:15", title: "Cook miso salmon", detail: "25 min · you have everything but bok choy", domain: .fuel, symbol: "frying.pan.fill"),
            Slot(time: "8:30", title: "Read: \(next?.title ?? "")", detail: "\(next?.minutesLeft ?? 0) min left · Priya added a highlight", domain: .learn, symbol: "book.fill"),
            Slot(time: "9:45", title: "Wind down", detail: "Journal one line · lights low at 10:30", domain: .mind, symbol: "moon.fill"),
        ]
    }

    private var timeline: some View {
        Card(padding: 14) {
            VStack(spacing: 0) {
                ForEach(Array(slots.enumerated()), id: \.element.id) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        Text(s.time)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                            .padding(.top, 8)
                        VStack(spacing: 0) {
                            IconTile(symbol: s.symbol, color: s.domain?.color ?? .gray, size: 32)
                            if i < slots.count - 1 {
                                Rectangle().fill(Color(.separator)).frame(width: 2).frame(maxHeight: .infinity)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).font(.body.weight(.semibold)).lineLimit(1)
                            Text(s.detail).font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.top, 5)
                        .padding(.bottom, 16)
                        Spacer(minLength: 0)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Check-in

    private var checkIn: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                if let m = life.todayMood {
                    PikoSays(text: m.rawValue >= 4
                             ? "Love that. You tend to feel like this on gym days — keep it going. 💪"
                             : "Thanks for telling me. Want to write a line about it? It stays on this iPhone.",
                             mood: m.rawValue >= 4 ? .happy : .listening)
                    NavigationLink {
                        JournalView()
                    } label: {
                        Label("Write in journal", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Domain.mind.color)
                    .controlSize(.large)
                } else {
                    Text("How's today feeling?").font(.headline)
                }
                HStack {
                    ForEach(Mood.allCases) { m in
                        Button { life.logMood(m) } label: {
                            VStack(spacing: 4) {
                                Text(m.emoji).font(.system(size: life.todayMood == m ? 38 : 30))
                                Text(m.label).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .opacity(life.todayMood == nil || life.todayMood == m ? 1 : 0.4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(m.label)
                    }
                }
                .sensoryFeedback(.selection, trigger: life.todayMood)
            }
        }
    }

    // MARK: Away digest

    private struct AwayItem: Identifiable {
        let id = UUID()
        var source: String, symbol: String, color: Color, title: String, detail: String, tier: PrivacyTier
    }

    private var away: [AwayItem] {
        [
            AwayItem(source: "Obsidian · Research", symbol: "diamond.fill", color: Color(hex: 0x7C5CE0),
                     title: "Priya and Marco added 3 notes", detail: "On Attention Is All You Need — one question is for you.", tier: .personal),
            AwayItem(source: "Inbox", symbol: "envelope.fill", color: Color(hex: 0x4F8DF3),
                     title: "2 emails need a reply", detail: "Your landlord confirmed Thursday for the heater. Sarah asked about Saturday.", tier: .personal),
            AwayItem(source: "AI research", symbol: "newspaper.fill", color: Color(hex: 0x6B6F86),
                     title: "3 papers worth a look", detail: "A new long-context benchmark, a bandit routing paper (relevant to me!), and an on-device distillation study.", tier: .public),
            AwayItem(source: "Sleep", symbol: "bed.double.fill", color: Domain.mind.color,
                     title: "7 h 12 m · resting HR 54", detail: "Better than your weekly average. Good day to push the squat.", tier: .private),
            AwayItem(source: "Home · Pi-hole", symbol: "shield.lefthalf.filled", color: Color(hex: 0x30A46C),
                     title: "1,284 trackers blocked", detail: "Mostly from one shopping app. Everything else is healthy.", tier: .private),
        ]
    }

    private var awayDigest: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(away) { a in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            IconTile(symbol: a.symbol, color: a.color, size: 26)
                            Text(a.source).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Text(a.title).font(.headline).lineLimit(2)
                        Text(a.detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
                        Spacer(minLength: 0)
                        Label(a.tier.rawValue, systemImage: a.tier.symbol).font(.caption.weight(.medium)).foregroundStyle(Theme.tierColor(a.tier))
                    }
                    .padding(16)
                    .frame(width: 250, height: 196, alignment: .topLeading)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
                    .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
                }
            }
            .padding(.horizontal, 16)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }

    // MARK: Tonight

    private var tonight: some View {
        Button { deskMode = true } label: {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [Color(hex: 0x1B1840), Color(hex: 0x3B2A6E), Color(hex: 0x7A4E8E)],
                               startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    for i in 0..<40 {
                        let x = CGFloat((i * 7919) % 1000) / 1000 * size.width
                        let y = CGFloat((i * 104729) % 1000) / 1000 * size.height * 0.7
                        let r: CGFloat = i % 5 == 0 ? 1.6 : 1
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.8)))
                    }
                    var streak = Path()
                    streak.move(to: CGPoint(x: size.width * 0.62, y: 26))
                    streak.addLine(to: CGPoint(x: size.width * 0.84, y: 62))
                    ctx.stroke(streak, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white]),
                                                             startPoint: CGPoint(x: size.width * 0.62, y: 26),
                                                             endPoint: CGPoint(x: size.width * 0.84, y: 62)), lineWidth: 2)
                }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Jupiter rises at 6:40 PM").font(.headline).foregroundStyle(.white)
                        Text("Geminids peak in 12 days — I'll wake the telescope.").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                        Label("Open Desk", systemImage: "rectangle.on.rectangle").font(.caption.weight(.bold))
                            .foregroundStyle(Theme.star).padding(.top, 4)
                    }
                    Spacer()
                    PikoView(mood: .idle, weather: .telescope, showsShadow: false).frame(width: 96, height: 90)
                }
                .padding(16)
            }
            .frame(height: 170)
            .clipShape(.rect(cornerRadius: 24))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }

    private var caughtUp: some View {
        VStack(spacing: 6) {
            PikoView(mood: .sleeping, showsShadow: false).frame(width: 60, height: 56)
            Text("That's everything for today.").font(.footnote.weight(.semibold))
            Text("Piko made this on your iPhone. Nothing here was uploaded.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
    }
}
