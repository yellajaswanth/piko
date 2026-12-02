import SwiftUI

/// Mind, Move, Fuel — the body and heart of the day. Learn lives in Library.
struct LifeView: View {
    @Environment(LifeStore.self) private var life
    @Environment(DisplayStore.self) private var display
    @Binding var tab: AppTab

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(eyebrow: "Today", title: "Life") { EmptyView() }

                    Card {
                        VStack(spacing: 16) {
                            DayRings(size: 190, lineWidth: 17)
                                .overlay {
                                    PikoView(mood: life.todayMood.map { $0.rawValue >= 4 ? .happy : .idle } ?? .idle,
                                             weather: display.dayLook, showsShadow: false)
                                        .frame(width: 66, height: 62)
                                }
                                .frame(maxWidth: .infinity)
                            Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                                GridRow {
                                    legend(.mind); legend(.move)
                                }
                                GridRow {
                                    legend(.fuel); legend(.learn)
                                }
                            }
                        }
                    }

                    NavigationLink { JournalView() } label: { mindCard }.buttonStyle(.plain)
                    NavigationLink { GymView() } label: { moveCard }.buttonStyle(.plain)
                    NavigationLink { FoodView() } label: { fuelCard }.buttonStyle(.plain)
                    Button { tab = .library } label: { learnCard }.buttonStyle(.plain)
                }
                .padding(.bottom, 24)
            }
            .background(PageBackground(tint: Domain.mind.color))
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }

    private func legend(_ d: Domain) -> some View {
        HStack(spacing: 8) {
            Circle().fill(d.color).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(d.title).font(.subheadline.weight(.semibold))
                Text(life.ringCaption(d)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Domain cards

    private func domainCard<Viz: View>(_ d: Domain, headline: String, detail: String, @ViewBuilder viz: () -> Viz) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    IconTile(symbol: d.symbol, color: d.color)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(d.title).font(.headline)
                        Text(d.what).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.system(.title3, design: .rounded, weight: .semibold))
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                viz()
            }
        }
    }

    private var mindCard: some View {
        domainCard(.mind, headline: life.todayMood.map { "Feeling \($0.label.lowercased()) \($0.emoji)" } ?? "Mostly good this week",
                   detail: "\(life.journal.count) entries · private to this iPhone") {
            HStack(spacing: 6) {
                ForEach(Array(life.moodHistory.suffix(14).enumerated()), id: \.offset) { _, m in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(m?.color ?? Color(.tertiarySystemFill))
                        .frame(height: 22)
                }
            }
        }
    }

    private var moveCard: some View {
        domainCard(.move, headline: "Leg day tonight", detail: "\(life.week.filter(\.done).count + 1) of 5 workouts this week · squat PR in reach") {
            HStack(spacing: 6) {
                ForEach(life.week) { w in
                    VStack(spacing: 4) {
                        Circle()
                            .fill(w.done ? Domain.move.color : (w.isToday ? Domain.move.color.opacity(0.25) : Color(.tertiarySystemFill)))
                            .overlay { if w.done { Image(systemName: "checkmark").font(.caption2.weight(.heavy)).foregroundStyle(.white) } }
                            .overlay { if w.isToday { Circle().strokeBorder(Domain.move.color, lineWidth: 2) } }
                            .frame(width: 26, height: 26)
                        Text(w.weekday).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var fuelCard: some View {
        domainCard(.fuel, headline: "\(life.calorieGoal - life.kcal) kcal left · \(life.proteinGoal - life.protein) g protein",
                   detail: "Tonight: miso salmon · groceries for 3 meals ready") {
            VStack(spacing: 8) {
                MacroBar(label: "Calories", value: life.kcal, goal: life.calorieGoal, unit: "", color: Domain.fuel.color)
                MacroBar(label: "Protein", value: life.protein, goal: life.proteinGoal, unit: "g", color: Color(hex: 0xE0568A))
            }
        }
    }

    private var learnCard: some View {
        domainCard(.learn, headline: "\(life.reading.count) papers in progress", detail: "\(life.readingStreak)-day reading streak · synced with Obsidian") {
            HStack(spacing: 10) {
                ForEach(life.reading) { p in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                        ProgressView(value: p.progress).tint(Domain.learn.color)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct MacroBar: View {
    var label: String
    var value: Int
    var goal: Int
    var unit: String
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.caption.weight(.semibold))
                Spacer()
                Text("\(value)\(unit) / \(goal)\(unit)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color.gradient).frame(width: g.size.width * min(1, Double(value) / Double(goal)))
                }
            }
            .frame(height: 8)
        }
        .animation(.spring, value: value)
    }
}
