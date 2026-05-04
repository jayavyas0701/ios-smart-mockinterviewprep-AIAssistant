import SwiftUI

@main
struct AgenticPrepAssistantApp: App {
    @StateObject private var store = PrepStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
