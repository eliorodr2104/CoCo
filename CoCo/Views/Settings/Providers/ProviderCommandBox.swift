#if os(macOS)
import AppKit
import SwiftUI

/// A command to run in a terminal, on a ground of its own inside a card.
struct ProviderCommandBox: View {

    let command: String

    var body: some View {
        CodeBoxView(
            code    : command,
            language: "bash",
            onCopy  : {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            }
        )
        .overlay {
            CoCoRadii.shape(CoCoRadii.codeBox)
                .fill(Color.primary.opacity(SettingsInk.field))
                .strokeBorder(Color.primary.opacity(SettingsInk.hairline))
                .allowsHitTesting(false)
        }
    }
}
#endif
