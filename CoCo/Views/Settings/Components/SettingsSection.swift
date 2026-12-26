import SwiftUI

/// A quiet name over a flat card, with a hairline between one thing and the next.
struct SettingsSection<Accessory: View, Content: View>: View {

    let title : String
    /// What the names of the rows leave unsaid, right under the card. One line, if it can be.
    var footer: String?
    /// What the search calls it, when it is found as a whole.
    var item  : SettingsItem?

    /// Beside the name, at the other end.
    @ViewBuilder
    var accessory: Accessory

    @ViewBuilder
    var content: Content

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                accessory
            }
            .frame(minHeight: 18)
            .padding(.horizontal, SettingsRowMetrics.inset)

            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle()
                                .fill(Color.primary.opacity(SettingsInk.hairline))
                                .frame(height: 1)
                                .padding(.leading, SettingsRowMetrics.inset)
                        }
                        row
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(theme.surfaceColorName), in: shape)
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(Color.primary.opacity(SettingsInk.hairline))
                    .allowsHitTesting(false)
            }
            .settingsLanding(item, cornerRadius: CoCoRadii.codeBox)

            if let footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, SettingsRowMetrics.inset)
            }
        }
    }
}

extension SettingsSection where Accessory == EmptyView {

    init(
        title               : String,
        footer              : String? = nil,
        item                : SettingsItem? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(title: title, footer: footer, item: item, accessory: { EmptyView() }, content: content)
    }
}
