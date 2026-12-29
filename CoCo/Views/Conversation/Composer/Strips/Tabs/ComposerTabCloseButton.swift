#if os(macOS)
import SwiftUI

/// The cross at the end of a row above the composer.
struct ComposerTabCloseButton: View {

    let title : String
    let help  : String
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 12))
            .buttonStyle(.plain)
            .foregroundStyle(Color(ComposerBox.quietLabel))
            .frame(width: 20, height: 24)
            .contentShape(Rectangle())
            .help(help)
    }
}
#endif
