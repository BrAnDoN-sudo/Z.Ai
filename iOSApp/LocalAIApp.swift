import SwiftUI

@main
struct LocalAIApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var store = LocalAIStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
                .onAppear {
                    store.restoreFromSettings(settings)
                }
        }
    }
}