#if os(macOS)
import SwiftUI

/// The menu's `Check for Updates…`. The answer is in the window's toolbar, so the window comes back if it was closed.
struct CheckForUpdatesCommand: View {

    let model: UpdateModel

    @Environment(\.openWindow)
    private var openWindow

    var body: some View {
        Button("Check for Updates…") {
            openWindow(id: "main")
            model.check()
        }
    }
}
#endif
