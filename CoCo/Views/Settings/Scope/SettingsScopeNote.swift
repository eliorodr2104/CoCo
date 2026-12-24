#if os(macOS)
import SwiftUI

/// Whose value a row shows, and what it would be without the project's own.
struct SettingsScopeNote: View {

    let title       : String
    let isOverridden: Bool
    /// What the project has when it has nothing of its own.
    let inherited   : String
    let onReset     : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(spacing: 7) {
            if isOverridden {
                StatusPill(title: "Project override", color: Color(theme.accentColorName))
                Text("This Mac: \(inherited)")
                    .foregroundStyle(SettingsInk.quiet)
                Button("Reset", action: onReset)
                    .buttonStyle(.plain)
                    .fontWeight(.medium)
                    .foregroundStyle(SettingsInk.word(Color(theme.accentColorName), in: colorScheme, on: theme))
                    .pointerStyle(.link)
                    .help("Take the project’s own value away")
                    .accessibilityLabel("Reset \(title)")
            } else {
                StatusPill(title: "Global")
                Text("Inherits: \(inherited)")
                    .foregroundStyle(SettingsInk.quiet)
            }
        }
        .font(.system(size: 11.5))
        .padding(.top, 2)
    }
}
#endif
