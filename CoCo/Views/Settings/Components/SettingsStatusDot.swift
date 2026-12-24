import SwiftUI

/// The state of something that runs apart from CoCo: a full dot when it is known, else an empty ring.
struct SettingsStatusDot: View {

    /// Nil when there is nothing to say of it.
    let color: Color?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let ink = color.map { $0.legible(in: colorScheme, on: theme) }

        Circle()
            .fill(ink ?? .clear)
            .strokeBorder(ink ?? Color.primary.opacity(0.5), lineWidth: 1.5)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}
