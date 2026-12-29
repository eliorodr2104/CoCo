import SwiftUI

/// What went wrong with a provider, beside what was asked of it.
struct ProviderErrorText: View {

    let message: String

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Text(message)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsInk.word(.red, in: colorScheme, on: theme))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
