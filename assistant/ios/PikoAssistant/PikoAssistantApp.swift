import SwiftUI

@main
struct PikoAssistantApp: App {
    @State private var store = ChatStore()
    @State private var display = DisplayStore()
    @State private var life = LifeStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .environment(life)
                .environment(display)
                .task { await display.run() }
                .tint(Theme.amber)
        }
    }
}
