import SwiftUI

/// Tabs of the app. Today is home; Piko is the conversation.
enum AppTab: Hashable { case today, piko, life, library }

// MARK: - Page chrome

/// Soft warm paper behind every non-chat tab, so the app reads as one place.
struct PageBackground: View {
    var tint: Color = Theme.amber
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(colors: [tint.opacity(scheme == .dark ? 0.22 : 0.16), .clear],
                           startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}

/// Large rounded page title with an optional Piko beside it.
struct PageHeader<Trailing: View>: View {
    var eyebrow: String
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)
                Text(title)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

struct SectionTitle: View {
    var title: String
    var action: String? = nil
    var onAction: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(.title3, design: .rounded, weight: .bold))
            Spacer()
            if let action {
                Button(action, action: onAction).font(.subheadline.weight(.semibold))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }
}

/// The one card style used throughout. Content, not chrome — so no glass here.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
            .padding(.horizontal, 16)
    }
}

/// Small colored icon tile, like Settings.
struct IconTile: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.28))
    }
}

struct Chip: View {
    var text: String
    var color: Color = .secondary
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(color.opacity(0.12), in: .capsule)
    }
}

/// "Private · stays on this iPhone" — the privacy promise, said the same way everywhere.
struct PrivacyNote: View {
    var tier: PrivacyTier
    var text: String

    var body: some View {
        Label(text, systemImage: tier.symbol)
            .font(.caption)
            .foregroundStyle(Theme.tierColor(tier))
    }
}

// MARK: - Rings

struct Ring: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.spring(duration: 0.8, bounce: 0.2), value: progress)
    }
}

/// Four concentric rings — Mind, Move, Fuel, Learn — the whole day at a glance.
struct DayRings: View {
    @Environment(LifeStore.self) private var life
    var size: CGFloat = 150
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            ForEach(Array(Domain.allCases.enumerated()), id: \.element) { i, d in
                Ring(progress: life.ring(d), color: d.color, lineWidth: lineWidth)
                    .padding(CGFloat(i) * (lineWidth + 2))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Domain.allCases.map { "\($0.title) \(Int(life.ring($0) * 100)) percent" }.joined(separator: ", "))
    }
}

/// A Piko-voiced insight. Piko speaks in cards, not notifications.
struct PikoSays: View {
    var text: LocalizedStringKey
    var mood: PikoMood = .idle
    var weather: WeatherMood? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PikoView(mood: mood, weather: weather, showsShadow: false)
                .frame(width: 44, height: 42)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension Date {
    var shortDay: String { formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
}
