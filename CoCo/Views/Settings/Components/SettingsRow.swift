import SwiftUI

/// What can be set and a line about it, with its control at the other end.
struct SettingsRow<Note: View, Control: View>: View {

    let title   : String
    var detail  : String?
    var item    : SettingsItem?
    /// It shows the chosen project's value. Any other says that it is this Mac's while a project is chosen.
    var isScoped = false

    /// Under the words, for whose the value is.
    @ViewBuilder
    var note: Note

    @ViewBuilder
    var control: Control

    @Environment(\.settingsProject)
    private var project

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(title)
                        .font(.system(size: 13))
                    if project != nil, !isScoped {
                        StatusPill(title: "This Mac")
                            .help("A project can’t have its own")
                            .transition(.opacity)
                    }
                }
                if let detail {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
                note
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Its name is the row's.
            control
                .labelsHidden()
        }
        .padding(.horizontal, SettingsRowMetrics.inset)
        .padding(.vertical, SettingsRowMetrics.vertical)
        .frame(minHeight: SettingsRowMetrics.minHeight)
        .settingsLanding(item, cornerRadius: CoCoRadii.control)
        .accessibilityElement(children: .contain)
    }
}

extension SettingsRow where Note == EmptyView {

    init(
        _ title             : String,
        detail              : String? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.init(title: title, detail: detail, note: { EmptyView() }, control: control)
    }

    init(
        _ item              : SettingsItem,
        detail              : String? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.init(title: item.title, detail: detail, item: item, note: { EmptyView() }, control: control)
    }
}
