import SwiftUI

@main
struct PikoAssistantApp: App {
    @State private var store = ChatStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.amber)
        }
    }
}
