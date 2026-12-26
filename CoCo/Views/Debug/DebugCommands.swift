#if DEBUG && os(macOS)
import SwiftUI

/// The Debug menu: states that are hard to reach by hand, filled with made-up data.
struct DebugCommands: Commands {

    @Bindable
    var state: DebugPreviewState

    let updates: UpdateModel
    let shell  : ShellModel

    var body: some Commands {
        CommandMenu("Debug") {
            Toggle("Show Sample Usage Dashboard", isOn: $state.showsSampleUsageDashboard)

            Divider()

            Toggle("Show Sample Chat, with Its Toolbar", isOn: $state.showsShowcase)
            Button("Open Sample Context & Usage") { state.open(.usage) }
            Button("Open Sample Details") { state.open(.details(.changes)) }
            Button("Open Sample Commits") { state.open(.details(.commits)) }
            Button("Open Sample Worktrees") { state.open(.details(.worktrees)) }
            Button("Open Sample Changes over the Composer") { state.open(.changes) }
            Button("Play Sample Answer", action: state.playAnswer)
                .disabled(!state.showsShowcase)
            Button("Clear Sample Workspace") { state.showsShowcase = false }
                .disabled(!state.showsShowcase)

            Divider()

            Button("Open Terminal Card") { shell.openSampleTerminal(inDetails: false) }
            Button("Open Terminal in Details") { shell.openSampleTerminal(inDetails: true) }

            Divider()

            Toggle("Show Sample Stacked Queue (5+)", isOn: $state.showsStackedQueue)
            Toggle("Show Sample Queue Strip", isOn: $state.showsQueue)
            Toggle("Show Sample Steer Strip", isOn: $state.showsSteer)
            Toggle("Show Sample Quote Strip", isOn: $state.showsQuote)
            Toggle("Show Sample Quotes (3, with Notes)", isOn: $state.showsQuotes)
            Toggle("Propose Sample Fix", isOn: $state.showsFailure)
            Button("Write Sample Quote…", action: state.writeQuote)
            Button("Clear Sample Strips", action: state.clearStrips)
                .disabled(!state.hasStrips)

            Divider()

            Toggle("Show Sample Attachments", isOn: $state.showsAttachments)

            Divider()

            Toggle("Show Answering Light", isOn: $state.isAnswering)
            Button("Pulse Tool Started", action: state.startTool)
            Toggle("Show Permission Request Light", isOn: $state.isAskingPermission)
            Button("Accept Steer (Dissolve)", action: state.acceptSteer)
                .disabled(!state.showsSteer)
            Button("Trigger Rim Wave", action: state.sendWave)
            Button("Flash Sidebar Reply Sheen", action: state.flashSheen)

            Divider()

            Button("Play Sample Update") { updates.check() }
            Button("Show What’s New") { ReleaseHighlights.all.last.map(updates.present) }
        }
    }
}
#endif
