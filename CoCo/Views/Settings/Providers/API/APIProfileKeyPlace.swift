#if os(macOS)
import SwiftUI

/// Where a saved key is, and the only server it is sent to.
struct APIProfileKeyPlace: View {

    let origin: String

    var body: some View {
        Label("In Keychain, only for \(origin)", systemImage: "lock.fill")
            .font(.system(size: 12))
            .foregroundStyle(SettingsInk.quiet)
            .lineLimit(1)
            .truncationMode(.middle)
            .help("In your macOS Keychain, and sent only to this server")
            .accessibilityLabel("Key saved in your macOS Keychain, sent only to \(origin)")
    }
}
#endif
