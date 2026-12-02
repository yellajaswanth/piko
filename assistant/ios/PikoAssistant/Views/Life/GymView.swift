import SwiftUI
import Charts

struct GymView: View {
    @Environment(LifeStore.self) private var life

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                weekStrip

                Card {
                    HStack(spacing: 16) {
                        Ring(progress: Double(life.setsDone) / Double(life.setsTotal), color: Domain.move.color, lineWidth: 10)
                            .frame(width: 70, height: 70)
                            .overlay {
                                Text("\(life.setsDone)/\(life.setsTotal)").font(.system(.subheadline, design: .rounded, weight: .bold)).monospacedDigit()
                            }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Leg day").font(.system(.title2, design: .rounded, weight: .bold))
                            Text("4 exercises · ~55 min · 6:00 PM").font(.subheadline).foregroundStyle(.secondary)
                            Chip(text: "Squat PR attempt", color: Domain.move.color, symbol: "trophy.fill")
                        }
                    }
                }

                SectionTitle(title: "Workout")
                ForEach(life.workout) { ex in
                    Card(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(ex.name).font(.headline)
                                Spacer()
                                if let n = ex.note { Text(n).font(.caption.weight(.semibold)).foregroundStyle(Domain.move.color) }
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                        Button { life.toggleSet(ex.id, s.id) } label: {
                                            VStack(spacing: 2) {
                                                Text("Set \(i + 1)").font(.caption2.weight(.semibold))
                                                    .foregroundStyle(s.done ? .white.opacity(0.85) : .secondary)
                                                Text("\(s.reps) × \(s.weight)").font(.system(.subheadline, design: .rounded, weight: .bold)).monospacedDigit()
                                                Image(systemName: s.done ? "checkmark.circle.fill" : "circle")
                                                    .font(.footnote)
                                            }
                                            .foregroundStyle(s.done ? .white : .primary)
                                            .frame(width: 74, height: 72)
                                            .background(s.done ? AnyShapeStyle(Domain.move.color.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)),
                                                        in: .rect(cornerRadius: 16))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Set \(i + 1), \(s.reps) reps at \(s.weight) pounds, \(s.done ? "done" : "not done")")
                                    }
                                }
                            }
                        }
                    }
                }
                .sensoryFeedback(.success, trigger: life.setsDone)

                SectionTitle(title: "Volume")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pounds moved per week").font(.caption).foregroundStyle(.secondary)
                        Chart(life.weeklyVolume, id: \.week) { w in
                            BarMark(x: .value("Week", w.week), y: .value("lbs", w.lbs))
                                .foregroundStyle(w.week == "Dec 1" ? Domain.move.color.opacity(0.4) : Domain.move.color)
                                .clipShape(.rect(cornerRadius: 6))
                        }
                        .chartYAxis { AxisMarks(format: IntegerFormatStyle<Int>().notation(.compactName)) }
                        .frame(height: 160)
                    }
                }

                Card {
                    PikoSays(text: "You slept 7 h and felt **great** last leg day. If 235 moves fast on set 3, go for a 4th. I'll keep the rest timer at 3:00.",
                             mood: .happy)
                }
            }
            .padding(.vertical, 12)
        }
        .background(PageBackground(tint: Domain.move.color))
        .navigationTitle("Move")
        .toolbarVisibility(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            Button {} label: {
                Label("Start workout", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Domain.move.color)
            .controlSize(.extraLarge)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private var weekStrip: some View {
        HStack(spacing: 8) {
            ForEach(life.week) { w in
                VStack(spacing: 6) {
                    Text(w.weekday).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    Text(w.name).font(.caption2.weight(.bold))
                        .foregroundStyle(w.done ? .white : w.isToday ? Domain.move.color : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(w.done ? AnyShapeStyle(Domain.move.color.gradient)
                                    : w.isToday ? AnyShapeStyle(Color(.secondarySystemGroupedBackground)) : AnyShapeStyle(Color(.tertiarySystemFill)),
                                    in: .rect(cornerRadius: 12))
                        .overlay { if w.isToday { RoundedRectangle(cornerRadius: 12).strokeBorder(Domain.move.color, lineWidth: 2) } }
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
