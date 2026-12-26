#if os(macOS)
import SwiftUI

/// A pane's symbol, coloured here. A tint given to the list goes grey until the window is key, which showed as a
/// flicker each time Settings came up.
struct SettingsSidebarIcon: View {

    let symbolName: String

    @Environment(\.cocoTheme)
    private var theme

    /// Raised on a row filled with the accent, where the accent itself would be lost.
    @Environment(\.backgroundProminence)
    private var prominence

    var body: some View {
        Image(systemName: symbolName)
            .foregroundStyle(prominence == .increased ? .white : Color(theme.accentColorName))
    }
}
#endif
