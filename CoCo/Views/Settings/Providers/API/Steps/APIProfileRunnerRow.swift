#if os(macOS)
import SwiftUI

/// Which tool on this Mac the chats with a server run in.
struct APIProfileRunnerRow: View {

    let store: CLIProxyStore

    var body: some View {
        let runner = store.configuration.usedRunner

        SettingsRow("Runs through") {
            SettingsSegmented(
                title    : "Runs through",
                values   : APIRunner.allCases,
                label    : \.title,
                selection: Binding(get: { runner }, set: { store.setRunner($0) })
            )
        }
        .help("Chats run in it on this Mac, and ask \(store.kind.title) for the answers. \(runner.requirement)")
    }
}
#endif
