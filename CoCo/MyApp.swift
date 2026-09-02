import SwiftUI

@main struct MyApp: App {

    #if os(macOS)
    @State
    private var services = AppServices()
    #endif

    var body: some Scene {
        WindowGroup {
            #if os(macOS)
            ContentView(services: services)
            #else
            ContentView()
            #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appSettings) {
                Button("Set Up Agents…") {
                    services.isOnboardingPresented = true
                }
            }
        }
        #endif

        #if os(macOS)
        Settings {
            CoCoSettingsView(services: services)
        }
        .windowResizability(.contentMinSize)
        #endif
    }
}
