import SwiftUI

/// The system's button, without the theme's tint: that is for the one that finishes something.
struct SettingsButtonStyle: PrimitiveButtonStyle {

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(.bordered)
            .tint(.primary)
    }
}

extension PrimitiveButtonStyle where Self == SettingsButtonStyle {

    static var settings: SettingsButtonStyle { SettingsButtonStyle() }
}
