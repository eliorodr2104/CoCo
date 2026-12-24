import SwiftUI

/// Something the person should know before going on, with what can be done about it.
struct SettingsNotice<Actions: View>: View {

    var title  : String?
    let message: String
    var symbol = "exclamationmark.triangle.fill"
    var color  = Color.orange

    @ViewBuilder
    var actions: Actions

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsInk.word(color, in: colorScheme, on: theme))
                .frame(height: 16)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                }
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(title == nil ? Color.primary : SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                HStack(spacing: 8) { actions }
                    .padding(.top, 5)
            }
        }
        .settingsBlock()
    }
}

extension SettingsNotice where Actions == EmptyView {

    /// What went wrong.
    init(error: String) {
        self.init(message: error, symbol: "exclamationmark.circle.fill", color: .red) { EmptyView() }
    }
}
