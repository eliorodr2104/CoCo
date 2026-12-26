#if os(macOS)
import SwiftUI

/// The line of light under the chosen tab of `Details`, as under the chosen of `SectionWords`.
struct InspectorTabLight: View {

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let accent = Color(theme.accentColorName).legible(in: colorScheme, on: theme)

        LinearGradient(
            stops: [
                .init(color: accent.opacity(0), location: 0),
                .init(color: accent, location: 0.22),
                .init(color: accent, location: 0.78),
                .init(color: accent.opacity(0), location: 1),
            ],
            startPoint: .leading,
            endPoint  : .trailing
        )
        .frame(height: 1.5)
    }
}
#endif
