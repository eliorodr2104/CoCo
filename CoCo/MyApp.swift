import SwiftUI

@main struct MyApp: App {

    #if os(macOS)
    @NSApplicationDelegateAdaptor
    private var delegate: AppDelegate

    @State
    private var shell: ShellModel

    init() {
        let shell = ShellModel(services: AppServices())
        shell.conversation.preopenDelay = .milliseconds(300)
        _shell = State(initialValue: shell)
        delegate.beforeQuit = {
            await shell.prepareToQuit()
        }
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        // One window, as there is one history: a second would write its own over it.
        Window("CoCo", id: "main") {
            ContentView(model: shell)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appSettings) {
                Button("Set Up Agents…") {
                    shell.services.isOnboardingPresented = true
                }
            }
            // An app of one window is given no File menu, and with it no ⌘W.
            CommandGroup(replacing: .saveItem) {
                Button("Close") {
                    NSApplication.shared.sendAction(#selector(NSWindow.performClose(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("w")
            }
            #if DEBUG
            DebugCommands(state: shell.services.debugPreview)
            #endif
        }

        Settings {
            CoCoSettingsView(services: shell.services)
        }
        .windowResizability(.contentMinSize)
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }
}
