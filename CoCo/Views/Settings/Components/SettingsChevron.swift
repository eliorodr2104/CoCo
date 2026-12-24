import SwiftUI

/// Whether what it belongs to is open.
struct SettingsChevron: View {

    let isOpen: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(SettingsInk.quiet)
            .rotationEffect(.degrees(isOpen ? 90 : 0))
            .animation(reducesMotion ? nil : .easeInOut(duration: 0.2), value: isOpen)
            .frame(width: 12)
            .accessibilityHidden(true)
    }
}
