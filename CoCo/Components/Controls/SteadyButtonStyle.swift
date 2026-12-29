#if os(macOS)
import SwiftUI

/// Draws only the label, pressed or not. The plain style dims it, which shows as a flicker where the
/// label changes while its menu closes.
struct SteadyButtonStyle: ButtonStyle {

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
#endif
