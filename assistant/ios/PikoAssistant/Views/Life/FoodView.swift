import SwiftUI

/// Diet log, the week's meal plan, tonight's recipe and the grocery list — one place for food.
struct FoodView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case today = "Today", plan = "Meal plan", groceries = "Groceries"
        var id: String { rawValue }
    }

    @Environment(LifeStore.self) private var life
    @State private var section: Pane = .today

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Section", selection: $section) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                switch section {
                case .today: today
                case .plan: plan
                case .groceries: groceries
                }
            }
            .padding(.vertical, 12)
            .animation(.snappy, value: section)
        }
        .background(PageBackground(tint: Domain.fuel.color))
        .navigationTitle("Fuel")
        .toolbarVisibility(.hidden, for: .tabBar)
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: 16) {
            Card {
                HStack(spacing: 18) {
                    Ring(progress: Double(life.kcal) / Double(life.calorieGoal), color: Domain.fuel.color, lineWidth: 12)
                        .frame(width: 96, height: 96)
                        .overlay {
                            VStack(spacing: 0) {
                                Text("\(life.calorieGoal - life.kcal)").font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                                    .contentTransition(.numericText())
                                Text("kcal left").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    VStack(spacing: 10) {
                        MacroBar(label: "Protein", value: life.protein, goal: life.proteinGoal, unit: "g", color: Color(hex: 0xE0568A))
                        MacroBar(label: "Carbs", value: 168, goal: 250, unit: "g", color: Color(hex: 0xF4B40A))
                        MacroBar(label: "Fat", value: 46, goal: 75, unit: "g", color: Color(hex: 0x2BB3A3))
                    }
                }
            }

            SectionTitle(title: "Logged")
            Card(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(life.meals) { m in
                        HStack(spacing: 12) {
                            IconTile(symbol: m.symbol, color: Domain.fuel.color.opacity(0.85))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.slot).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(m.name).font(.subheadline.weight(.medium))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("\(m.kcal)").font(.subheadline.weight(.semibold)).monospacedDigit()
                                Text("\(m.protein) g protein").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                        if m.id != life.meals.last?.id { Divider().padding(.leading, 56) }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {} label: { Label("Snap a meal", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
                Button { life.logMeal("Miso salmon & rice", kcal: 620, protein: 42) } label: {
                    Label("Log tonight's dinner", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).tint(Domain.fuel.color)
            }
            .controlSize(.large)
            .padding(.horizontal, 16)

            Card {
                PikoSays(text: "Salmon tonight puts you right at your protein goal. Photos of food are read on-device — **no pictures leave your phone**.", mood: .happy)
            }
        }
    }

    // MARK: Plan + tonight's recipe

    private var plan: some View {
        VStack(alignment: .leading, spacing: 16) {
            recipeCard

            SectionTitle(title: "This week", action: "Regenerate") {}
            Card(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(life.plan) { d in
                        HStack(alignment: .top, spacing: 12) {
                            Text(d.day)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(d.isToday ? .white : .primary)
                                .frame(width: 44, height: 44)
                                .background(d.isToday ? AnyShapeStyle(Domain.fuel.color.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)), in: .circle)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(d.dinner).font(.subheadline.weight(.semibold))
                                Text("\(d.breakfast) · \(d.lunch)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        if d.id != life.plan.last?.id { Divider().padding(.leading, 66) }
                    }
                }
            }
            Text("Planned around your protein goal, leftovers for lunch, and pizza on Friday because life is short.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20)
        }
    }

    private var recipeCard: some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(colors: [Color(hex: 0xFFB36B), Color(hex: 0xE2574C)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "fish.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(.white.opacity(0.25))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 24)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TONIGHT · 7:15 PM").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.85))
                        Text("Miso-glazed salmon").font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(.white)
                        Text("25 min · 2 servings · 620 kcal").font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(16)
                }
                .frame(height: 140)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(life.recipe.enumerated()), id: \.element.id) { i, step in
                        Button { life.toggleStep(step.id) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: step.done ? "checkmark.circle.fill" : "\(i + 1).circle")
                                    .font(.title3)
                                    .foregroundStyle(step.done ? Domain.fuel.color : .secondary)
                                Text(step.text).font(.subheadline)
                                    .strikethrough(step.done).foregroundStyle(step.done ? .secondary : .primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if let m = step.minutes { Text("\(m) min").font(.caption).foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 8)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {} label: {
                        Label("Cook with Piko — hands-free", systemImage: "waveform").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).tint(Theme.ink).controlSize(.large)
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .clipShape(.rect(cornerRadius: 24))
        }
    }

    // MARK: Groceries

    private var groceries: some View {
        let aisles = Dictionary(grouping: life.groceries, by: \.aisle).sorted { $0.key < $1.key }
        let left = life.groceries.filter { !$0.have }.count
        return VStack(alignment: .leading, spacing: 16) {
            Card {
                PikoSays(text: "**\(left) things to buy** for this week's plan. I skipped what you already have.", mood: .idle)
            }
            ForEach(aisles, id: \.key) { aisle, items in
                SectionTitle(title: aisle)
                Card(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(items) { g in
                            Button { life.toggleGrocery(g.id) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: g.have ? "checkmark.circle.fill" : "circle")
                                        .font(.title3).foregroundStyle(g.have ? Domain.fuel.color : .secondary)
                                    Text(g.name).strikethrough(g.have).foregroundStyle(g.have ? .secondary : .primary)
                                    Spacer()
                                }
                                .padding(10)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Button {} label: { Label("Send to Reminders", systemImage: "checklist").frame(maxWidth: .infinity) }
                .buttonStyle(.glass).controlSize(.large).padding(.horizontal, 16)
        }
    }
}
