import SwiftUI


// MARK: - Page chrome

/// Soft warm paper behind the app.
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
