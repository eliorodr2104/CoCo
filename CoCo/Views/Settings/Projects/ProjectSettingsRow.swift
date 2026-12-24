#if os(macOS)
import SwiftUI

/// A project to look at the settings of: its folder, its remote, and whether it does anything its own way.
struct ProjectSettingsRow: View {

    let project     : SidebarProject
    let remote      : String?
    let hasOverrides: Bool
    let isSelected  : Bool
    let action      : () -> Void

    @State
    private var isHovered = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let accent = Color(theme.accentColorName)

        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: isSelected ? "folder.fill" : "folder")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSelected ? SettingsInk.word(accent, in: colorScheme, on: theme) : SettingsInk.quiet)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    Group {
                        Text(project.folderURL?.path(percentEncoded: false) ?? "No folder linked")
                        if let remote {
                            Label(remote, systemImage: "arrow.triangle.branch")
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if hasOverrides {
                    StatusPill(title: "Overrides", color: accent)
                }
            }
            .settingsBlock()
            .background { Rectangle().fill(Color.primary.opacity(isSelected ? SettingsInk.selected : isHovered ? SettingsInk.selected / 2 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(SteadyButtonStyle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
