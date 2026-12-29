#if os(macOS)
import SwiftUI

/// Where a saved key is, and the only server it is sent to.
struct APIProfileKeyPlace: View {

    let origin: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
            ProviderMorphText(text: "In Keychain, only for \(origin)", size: 12, color: SettingsInk.quiet, fillsWidth: true)
        }
        .contentShape(Rectangle())
        .help("In your macOS Keychain, and sent only to this server")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Key saved in your macOS Keychain, sent only to \(origin)")
    }
}
#endif
