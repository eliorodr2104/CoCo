#if os(macOS)
import SwiftUI

/// A row that is on or off, for this Mac alone.
struct SettingsToggle: View {

    let item  : SettingsItem
    var detail: String?

    @Binding
    var isOn: Bool

    var body: some View {
        SettingsRow(item, detail: detail) {
            Toggle(item.title, isOn: $isOn)
        }
    }
}
#endif
