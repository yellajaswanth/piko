import SwiftUI

@main
struct PikoAssistantApp: App {
    @State private var store = ChatStore()
    @State private var display = DisplayStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(display)
                .task { await display.run() }
                .tint(Theme.amber)
        }
    }
}
