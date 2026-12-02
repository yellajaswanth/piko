import SwiftUI

/// Four tabs. Today tells you what matters; Piko is who you talk to;
/// Life is how you're doing; Library is what you're learning.
struct MainTabView: View {
    @State private var tab: AppTab = .today

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.horizon.fill", value: .today) {
                TodayView(tab: $tab)
            }
            Tab("Piko", systemImage: "sparkles", value: .piko) {
                RootView()
            }
            Tab("Life", systemImage: "circle.circle", value: .life) {
                LifeView(tab: $tab)
            }
            Tab("Library", systemImage: "books.vertical.fill", value: .library) {
                LibraryView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        #if DEBUG
        .onAppear {
            switch UserDefaults.standard.string(forKey: "tab") {
            case "piko": tab = .piko
            case "life": tab = .life
            case "library": tab = .library
            default: break
            }
        }
        #endif
    }
}
