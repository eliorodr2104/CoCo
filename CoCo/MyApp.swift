import AppIntents
import SwiftUI

@main struct MyApp: App {

    #if os(macOS)
    @NSApplicationDelegateAdaptor
    private var delegate: AppDelegate

    @State
    private var shell: ShellModel

    init() {
        let updates = Self.makeUpdates()
        let watcher = ProviderAuthWatcher(markers: Self.isRunForReal ? ProviderAuthMarker.known() : [])
        let shell   = ShellModel(services: AppServices(authWatcher: watcher, updates: updates))
        shell.conversation.preopenDelay = .milliseconds(300)
        if Self.isRunForReal { shell.editor.defaults = .standard }
        _shell = State(initialValue: shell)
        let intents = AppIntentRouter(shell: shell)
        AppDependencyManager.shared.add(dependency: intents)
        delegate.beforeQuit = {
            // Beside each other: both have to fit in the time quitting has.
            async let terminals: Void = shell.terminals.shutdownAll()
            await shell.prepareToQuit()
            await terminals
        }
        delegate.saveFiles      = { await shell.editor.save() }
        delegate.leavesFiles    = { UnsavedFilesWarning.quit.isAccepted(shell.editor.unsaved.map(\.name)) }
        // Without a terminal that runs neither asks. A restart ends them before it quits, which has nothing left to ask.
        delegate.confirmsQuit   = { TerminalsWarning.quit.isAccepted(running: shell.terminals.runningSessions().count) }
        updates.confirmsRestart = {
            UnsavedFilesWarning.restart.isAccepted(shell.editor.unsaved.filter(\.isStopped).map(\.name))
                && TerminalsWarning.restart.isAccepted(running: shell.terminals.runningSessions().count)
        }
        updates.noteLaunch(isNewInstall: !shell.onboarding.isCompleted)
        updates.hasRunningTurn   = { shell.hasRunningTurn }
        updates.prepareToRestart = { [delegate] in await delegate.prepareToRestart() }
        delegate.afterLaunch     = { updates.start() }
    }

    /// Not for tests, nor for previews.
    private static var isRunForReal: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] == nil && environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1"
    }

    /// Tests and previews have no updater and keep no history: nothing goes to the network, nor to the disk.
    private static func makeUpdates() -> UpdateModel {
        guard isRunForReal else { return UpdateModel() }

        #if DEBUG
        let updater: any SoftwareUpdating = DebugUpdater()
        #else
        let updater: any SoftwareUpdating = UpdateController()
        #endif
        return UpdateModel(updater: updater, historyURL: CoCoAppSupport.fileURL(named: "updates.json"))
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
            CommandGroup(after: .appInfo) {
                CheckForUpdatesCommand(model: shell.services.updates)
            }
            CommandGroup(after: .appSettings) {
                Button("Set Up Agents…") {
                    shell.services.isOnboardingPresented = true
                }
            }
            CommandGroup(replacing: .saveItem) {
                EditorCommands(services: shell.services)
            }
            CommandGroup(after: .textEditing) {
                EditorLineCommands(services: shell.services)
            }
            #if DEBUG
            DebugCommands(state: shell.services.debugPreview, updates: shell.services.updates, shell: shell)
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
