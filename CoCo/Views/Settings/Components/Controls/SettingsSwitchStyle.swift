import SwiftUI

/// The system's switch, as small as a grouped form has it.
struct SettingsSwitchStyle: ToggleStyle {

    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .controlSize(.small)
    }
}

extension ToggleStyle where Self == SettingsSwitchStyle {

    static var settings: SettingsSwitchStyle { SettingsSwitchStyle() }
}
