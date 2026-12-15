import SwiftUI

@main
struct LocalAIApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings = AppSettings()
    @StateObject private var store = LocalAIStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
                .onAppear {
                    store.loadPersistedHistory(defaultModelFileName: settings.modelFileName)
                    store.restoreFromSettings(settings)
                }
        }
        //Potentially buggy code
        //.onChange(of: scenePhase) { _, newPhase in
            //if newPhase == .inactive || newPhase == .background {
                //store.persistHistory()
            //}
        //}
    }
}