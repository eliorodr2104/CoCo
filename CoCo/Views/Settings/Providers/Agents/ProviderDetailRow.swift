#if os(macOS)
import SwiftUI

/// A fact in the detail of an agent: its name in a column of its own, and its value.
struct ProviderDetailRow<Content: View>: View {

    let title: String

    @ViewBuilder
    let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
                .frame(width: 84, alignment: .leading)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
