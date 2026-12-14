import SwiftUI

@main
struct PikoAssistantApp: App {
    @State private var store = NotesStore()
    @Environment(\.scenePhase) private var phase

    init() { DayTidier.registerBackgroundTask() }

    var body: some Scene {
        WindowGroup {
            DumpView()
                .environment(store)
                .tint(Theme.amber)
        }
        .onChange(of: phase) { _, now in
            guard now == .active else { return }
            DayTidier.scheduleBackgroundTask()
            Task { await store.tidier.runIfDue() }
        }
    }
}
