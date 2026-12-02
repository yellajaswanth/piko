import SwiftUI
import Observation

// Mock data for the illustration tabs (Today, Life, Library).
// Everything here is local and fake — no HealthKit, EventKit, or Obsidian access yet.

// MARK: - Domains

/// The four parts of a day Piko keeps track of. One color each, used everywhere.
enum Domain: String, CaseIterable, Identifiable {
    case mind, move, fuel, learn
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .mind:  Color(hex: 0x8E7CF0)
        case .move:  Color(hex: 0x30C26B)
        case .fuel:  Color(hex: 0xFF8A3D)
        case .learn: Color(hex: 0x4F8DF3)
        }
    }

    var symbol: String {
        switch self {
        case .mind:  "brain.head.profile"
        case .move:  "figure.strengthtraining.traditional"
        case .fuel:  "fork.knife"
        case .learn: "book.closed.fill"
        }
    }

    var what: String {
        switch self {
        case .mind:  "Journal & mood"
        case .move:  "Workouts"
        case .fuel:  "Food & cooking"
        case .learn: "Papers & notes"
        }
    }
}

// MARK: - Mind

enum Mood: Int, CaseIterable, Identifiable {
    case rough = 1, low, okay, good, great
    var id: Int { rawValue }
    var emoji: String { ["😣", "😕", "😐", "🙂", "😄"][rawValue - 1] }
    var label: String { ["Rough", "Low", "Okay", "Good", "Great"][rawValue - 1] }
    var color: Color {
        [Color(hex: 0x6B6F86), Color(hex: 0x8AA0C8), Color(hex: 0xC9B8F2), Color(hex: 0xA390F5), Color(hex: 0x7A5CF0)][rawValue - 1]
    }
}

struct JournalEntry: Identifiable {
    let id = UUID()
    var date: Date
    var mood: Mood
    var text: String
    var tags: [String]
}

// MARK: - Move

struct ExerciseSet: Identifiable {
    let id = UUID()
    var reps: Int
    var weight: Int
    var done = false
}

struct Exercise: Identifiable {
    let id = UUID()
    var name: String
    var sets: [ExerciseSet]
    var note: String? = nil
}

struct WorkoutDay: Identifiable {
    let id = UUID()
    var weekday: String
    var name: String
    var done: Bool
    var isToday = false
}

// MARK: - Fuel

struct MealLog: Identifiable {
    let id = UUID()
    var slot: String
    var name: String
    var kcal: Int
    var protein: Int
    var symbol: String
}

struct PlannedMeal: Identifiable {
    let id = UUID()
    var day: String
    var breakfast: String
    var lunch: String
    var dinner: String
    var isToday = false
}

struct GroceryItem: Identifiable {
    let id = UUID()
    var name: String
    var aisle: String
    var have = false
}

struct RecipeStep: Identifiable {
    let id = UUID()
    var text: String
    var minutes: Int?
    var done = false
}

// MARK: - Learn

struct Collaborator: Identifiable, Hashable {
    var id: String { initials }
    var name: String
    var initials: String
    var color: Color
}

struct Highlight: Identifiable {
    let id = UUID()
    var text: String
    var page: Int
    var by: Collaborator
    var note: String? = nil
}

struct Paper: Identifiable {
    enum Shelf: String, CaseIterable, Identifiable {
        case reading = "Reading", toRead = "To read", done = "Done"
        var id: String { rawValue }
    }

    let id = UUID()
    var title: String
    var authors: String
    var venue: String
    var year: Int
    var arxiv: String
    var shelf: Shelf
    var page: Int
    var pages: Int
    var lastRead: String
    var tldr: [String]
    var highlights: [Highlight]
    var myNotes: String
    var tags: [String]
    var cover: (Color, Color)
    var sharedToVault = true

    var progress: Double { Double(page) / Double(pages) }
    var minutesLeft: Int { (pages - page) * 4 }
    var noteFile: String {
        let first = authors.split(separator: " ").first.map(String.init)?.lowercased() ?? "paper"
        return "Papers/\(first.trimmingCharacters(in: .punctuationCharacters))\(year)-\(title.split(separator: " ").first!.lowercased()).md"
    }
}

struct SyncEvent: Identifiable {
    let id = UUID()
    var who: String
    var what: String
    var when: String
    var symbol: String
    var color: Color
}

struct DigestSummary: Identifiable {
    let id = UUID()
    var title: String
    var period: String
    var bullets: [String]
    var symbol: String
    var color: Color
}

// MARK: - Store

@Observable
final class LifeStore {
    // Mind
    var todayMood: Mood? = nil
    var journal: [JournalEntry]
    var moodHistory: [Mood?]   // last 35 days, oldest first; nil = no entry

    // Move
    var week: [WorkoutDay]
    var workout: [Exercise]
    var weeklyVolume: [(week: String, lbs: Int)]

    // Fuel
    var calorieGoal = 2200
    var proteinGoal = 150
    var meals: [MealLog]
    var plan: [PlannedMeal]
    var groceries: [GroceryItem]
    var recipe: [RecipeStep]

    // Learn
    var papers: [Paper]
    var syncLog: [SyncEvent]
    var summaries: [DigestSummary]
    var readingStreak = 4

    static let me = Collaborator(name: "You", initials: "JY", color: Domain.learn.color)
    static let priya = Collaborator(name: "Priya", initials: "PR", color: Color(hex: 0xE0568A))
    static let marco = Collaborator(name: "Marco", initials: "MA", color: Color(hex: 0x2BB3A3))
    var collaborators: [Collaborator] { [Self.me, Self.priya, Self.marco] }

    init() {
        let cal = Calendar.current
        func daysAgo(_ d: Int, _ h: Int = 21) -> Date {
            cal.date(byAdding: .day, value: -d, to: cal.date(bySettingHour: h, minute: 10, second: 0, of: .now)!)!
        }

        journal = [
            JournalEntry(date: daysAgo(1), mood: .great, text: "Hit a squat PR and actually finished the transformer paper section on attention. Felt sharp all day.", tags: ["gym", "focus"]),
            JournalEntry(date: daysAgo(2), mood: .okay, text: "Long day of meetings. Skipped the walk. Cooking the curry helped me unwind a little.", tags: ["work", "cooking"]),
            JournalEntry(date: daysAgo(3), mood: .good, text: "Called mom. Reading group with Priya and Marco went well — good debate about positional encodings.", tags: ["family", "reading group"]),
            JournalEntry(date: daysAgo(5), mood: .low, text: "Slept badly, everything felt slow. Short entry.", tags: ["sleep"]),
        ]
        let pattern: [Mood?] = [.good, .okay, nil, .great, .good, .low, .okay,
                                .good, .good, .great, nil, .okay, .good, .great,
                                .okay, .low, .rough, .okay, .good, nil, .good,
                                .great, .good, .okay, .good, .great, nil, .good,
                                .good, .low, nil, .good, .okay, .great, nil]
        moodHistory = pattern

        week = [
            WorkoutDay(weekday: "M", name: "Push", done: true),
            WorkoutDay(weekday: "T", name: "Legs", done: false, isToday: true),
            WorkoutDay(weekday: "W", name: "Rest", done: false),
            WorkoutDay(weekday: "T", name: "Pull", done: false),
            WorkoutDay(weekday: "F", name: "Run", done: false),
            WorkoutDay(weekday: "S", name: "Full", done: false),
            WorkoutDay(weekday: "S", name: "Rest", done: false),
        ]
        workout = [
            Exercise(name: "Back squat", sets: [.init(reps: 5, weight: 225, done: true), .init(reps: 5, weight: 225, done: true), .init(reps: 5, weight: 235), .init(reps: 5, weight: 235)], note: "PR attempt: 235"),
            Exercise(name: "Romanian deadlift", sets: [.init(reps: 8, weight: 185), .init(reps: 8, weight: 185), .init(reps: 8, weight: 185)]),
            Exercise(name: "Walking lunge", sets: [.init(reps: 12, weight: 40), .init(reps: 12, weight: 40), .init(reps: 12, weight: 40)]),
            Exercise(name: "Calf raise", sets: [.init(reps: 15, weight: 90), .init(reps: 15, weight: 90), .init(reps: 15, weight: 90)]),
        ]
        weeklyVolume = [("Nov 3", 31_200), ("Nov 10", 34_800), ("Nov 17", 29_400), ("Nov 24", 37_900), ("Dec 1", 12_600)]

        meals = [
            MealLog(slot: "Breakfast", name: "Greek yogurt, berries & granola", kcal: 420, protein: 32, symbol: "cup.and.saucer.fill"),
            MealLog(slot: "Lunch", name: "Chicken grain bowl", kcal: 640, protein: 48, symbol: "takeoutbag.and.cup.and.straw.fill"),
            MealLog(slot: "Snack", name: "Apple & almonds", kcal: 230, protein: 7, symbol: "carrot.fill"),
        ]
        plan = [
            PlannedMeal(day: "Mon", breakfast: "Overnight oats", lunch: "Lentil soup", dinner: "Chicken curry"),
            PlannedMeal(day: "Tue", breakfast: "Yogurt bowl", lunch: "Grain bowl", dinner: "Miso salmon & rice", isToday: true),
            PlannedMeal(day: "Wed", breakfast: "Eggs & toast", lunch: "Leftover salmon", dinner: "Veggie tacos"),
            PlannedMeal(day: "Thu", breakfast: "Overnight oats", lunch: "Turkey wrap", dinner: "Pasta e fagioli"),
            PlannedMeal(day: "Fri", breakfast: "Smoothie", lunch: "Leftover pasta", dinner: "Pizza night 🍕"),
            PlannedMeal(day: "Sat", breakfast: "Pancakes", lunch: "Farmers market", dinner: "Steak & greens"),
            PlannedMeal(day: "Sun", breakfast: "Shakshuka", lunch: "Meal prep", dinner: "Roast chicken"),
        ]
        groceries = [
            GroceryItem(name: "Salmon fillets ×2", aisle: "Seafood"),
            GroceryItem(name: "White miso", aisle: "Asian foods", have: true),
            GroceryItem(name: "Sushi rice", aisle: "Pantry", have: true),
            GroceryItem(name: "Corn tortillas", aisle: "Pantry"),
            GroceryItem(name: "Black beans ×2", aisle: "Pantry"),
            GroceryItem(name: "Bok choy", aisle: "Produce"),
            GroceryItem(name: "Avocados ×3", aisle: "Produce"),
            GroceryItem(name: "Limes", aisle: "Produce"),
            GroceryItem(name: "Greek yogurt", aisle: "Dairy"),
            GroceryItem(name: "Ditalini pasta", aisle: "Pantry"),
            GroceryItem(name: "Ribeye", aisle: "Meat"),
        ]
        recipe = [
            RecipeStep(text: "Whisk miso, mirin, soy and a little honey.", minutes: 2),
            RecipeStep(text: "Coat salmon and let it sit while the rice cooks.", minutes: 15),
            RecipeStep(text: "Broil salmon on high until caramelized.", minutes: 8),
            RecipeStep(text: "Sear bok choy with garlic and a splash of soy.", minutes: 4),
            RecipeStep(text: "Plate over rice, finish with sesame and scallions.", minutes: nil),
        ]

        let h1 = Highlight(text: "An attention function can be described as mapping a query and a set of key-value pairs to an output.", page: 3, by: Self.me)
        let h2 = Highlight(text: "Multi-head attention allows the model to jointly attend to information from different representation subspaces.", page: 5, by: Self.priya, note: "This is the bit to explain at reading group.")
        let h3 = Highlight(text: "We chose the sinusoidal version because it may allow the model to extrapolate to sequence lengths longer than the ones encountered during training.", page: 6, by: Self.marco, note: "Compare with RoPE?")
        papers = [
            Paper(title: "Attention Is All You Need", authors: "Vaswani, Shazeer, Parmar, et al.", venue: "NeurIPS", year: 2017, arxiv: "1706.03762",
                  shelf: .reading, page: 6, pages: 15, lastRead: "Yesterday",
                  tldr: ["Replaces recurrence entirely with **self-attention**, so training parallelizes across the sequence.",
                         "**Multi-head attention** lets each layer look at different relationships at once.",
                         "Beat the best translation models of its time at a fraction of the training cost."],
                  highlights: [h1, h2, h3],
                  myNotes: "Q/K/V finally clicked with the library analogy. Still fuzzy on why scaling by √d_k matters — ask Piko.",
                  tags: ["transformers", "reading group"], cover: (Color(hex: 0x4F8DF3), Color(hex: 0x7A5CF0))),
            Paper(title: "Denoising Diffusion Probabilistic Models", authors: "Ho, Jain, Abbeel", venue: "NeurIPS", year: 2020, arxiv: "2006.11239",
                  shelf: .reading, page: 3, pages: 25, lastRead: "3 days ago",
                  tldr: ["Generates images by learning to **reverse a gradual noising process**.", "A simple weighted objective works better than the full variational bound."],
                  highlights: [Highlight(text: "We show that a certain parameterization of diffusion models reveals an equivalence with denoising score matching.", page: 2, by: Self.me)],
                  myNotes: "", tags: ["generative"], cover: (Color(hex: 0xFF8A3D), Color(hex: 0xE0568A))),
            Paper(title: "Constitutional AI: Harmlessness from AI Feedback", authors: "Bai, Kadavath, Kundu, et al.", venue: "arXiv", year: 2022, arxiv: "2212.08073",
                  shelf: .toRead, page: 0, pages: 34, lastRead: "Added Nov 28",
                  tldr: ["Trains a helpful, harmless assistant using **a written set of principles** instead of human labels for harmfulness."],
                  highlights: [], myNotes: "", tags: ["alignment"], cover: (Color(hex: 0xC98A55), Color(hex: 0x8E5A30))),
            Paper(title: "A Contextual-Bandit Approach to Personalized News Article Recommendation", authors: "Li, Chu, Langford, Schapire", venue: "WWW", year: 2010, arxiv: "1003.0146",
                  shelf: .toRead, page: 0, pages: 10, lastRead: "Added Nov 12",
                  tldr: ["Introduces **LinUCB** — the bandit Piko's router is based on."],
                  highlights: [], myNotes: "Relevant to Piko's model router (DESIGN.md §3.4).", tags: ["bandits", "piko"], cover: (Color(hex: 0x30C26B), Color(hex: 0x2BB3A3))),
            Paper(title: "BERT: Pre-training of Deep Bidirectional Transformers", authors: "Devlin, Chang, Lee, Toutanova", venue: "NAACL", year: 2019, arxiv: "1810.04805",
                  shelf: .done, page: 16, pages: 16, lastRead: "Finished Nov 20",
                  tldr: ["Pre-trains a transformer encoder by **predicting masked words** from both directions."],
                  highlights: [], myNotes: "", tags: ["transformers"], cover: (Color(hex: 0x6B6F86), Color(hex: 0x3A3F55))),
        ]
        syncLog = [
            SyncEvent(who: "Priya", what: "added a highlight to Attention Is All You Need", when: "12 min ago", symbol: "highlighter", color: Self.priya.color),
            SyncEvent(who: "Piko", what: "updated the summary in attention2017.md", when: "1 hr ago", symbol: "sparkles", color: Theme.amber),
            SyncEvent(who: "Marco", what: "commented “Compare with RoPE?” on p. 6", when: "3 hr ago", symbol: "text.bubble", color: Self.marco.color),
            SyncEvent(who: "You", what: "marked BERT as done", when: "Nov 20", symbol: "checkmark.circle", color: Domain.learn.color),
        ]
        summaries = [
            DigestSummary(title: "Your week", period: "Nov 24 – 30",
                          bullets: ["4 workouts, new squat PR (225 × 5)", "Cooked 5 of 7 planned dinners", "Read 38 pages across 2 papers", "Mood mostly good — best on gym days"],
                          symbol: "calendar", color: Theme.amber),
            DigestSummary(title: "Reading group", period: "Thu, Nov 26",
                          bullets: ["Positional encodings: sinusoidal vs learned", "Priya presents multi-head attention next week", "Marco wants to add RoPE paper"],
                          symbol: "person.3.fill", color: Domain.learn.color),
            DigestSummary(title: "November", period: "Month in review",
                          bullets: ["16 workouts · 142k lbs moved", "21 journal entries · mostly Good", "3 papers finished", "Most-cooked: chicken curry (3×)"],
                          symbol: "chart.bar.fill", color: Domain.mind.color),
        ]
    }

    // MARK: Derived

    var kcal: Int { meals.map(\.kcal).reduce(0, +) }
    var protein: Int { meals.map(\.protein).reduce(0, +) }
    var setsDone: Int { workout.flatMap(\.sets).filter(\.done).count }
    var setsTotal: Int { workout.flatMap(\.sets).count }
    var reading: [Paper] { papers.filter { $0.shelf == .reading } }

    /// 0…1 progress for each ring on the Today / Life headers.
    func ring(_ d: Domain) -> Double {
        switch d {
        case .mind:  todayMood == nil ? 0.15 : 1
        case .move:  Double(setsDone) / Double(max(setsTotal, 1))
        case .fuel:  min(1, Double(kcal) / Double(calorieGoal))
        case .learn: 0.55
        }
    }

    func ringCaption(_ d: Domain) -> String {
        switch d {
        case .mind:  todayMood.map { "\($0.emoji) \($0.label)" } ?? "Check in"
        case .move:  "\(setsDone)/\(setsTotal) sets"
        case .fuel:  "\(kcal) kcal"
        case .learn: "22 of 40 min"
        }
    }

    // MARK: Actions

    func logMood(_ m: Mood) {
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { todayMood = m }
    }

    func saveEntry(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        withAnimation {
            journal.insert(JournalEntry(date: .now, mood: todayMood ?? .okay, text: t, tags: []), at: 0)
            if moodHistory.last == nil { moodHistory[moodHistory.count - 1] = todayMood ?? .okay }
        }
    }

    func toggleSet(_ ex: Exercise.ID, _ set: ExerciseSet.ID) {
        guard let i = workout.firstIndex(where: { $0.id == ex }),
              let j = workout[i].sets.firstIndex(where: { $0.id == set }) else { return }
        withAnimation(.spring(duration: 0.3)) { workout[i].sets[j].done.toggle() }
    }

    func toggleGrocery(_ id: GroceryItem.ID) {
        guard let i = groceries.firstIndex(where: { $0.id == id }) else { return }
        withAnimation { groceries[i].have.toggle() }
    }

    func toggleStep(_ id: RecipeStep.ID) {
        guard let i = recipe.firstIndex(where: { $0.id == id }) else { return }
        withAnimation { recipe[i].done.toggle() }
    }

    func logMeal(_ name: String, kcal: Int, protein: Int) {
        withAnimation { meals.append(MealLog(slot: "Dinner", name: name, kcal: kcal, protein: protein, symbol: "frying.pan.fill")) }
    }

    func setShared(_ id: Paper.ID, _ shared: Bool) {
        guard let i = papers.firstIndex(where: { $0.id == id }) else { return }
        papers[i].sharedToVault = shared
    }
}
