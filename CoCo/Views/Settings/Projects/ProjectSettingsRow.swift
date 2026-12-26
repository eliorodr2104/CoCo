#if os(macOS)
import SwiftUI

/// A project to look at the settings of: its folder, its remote, and whether it does anything its own way.
struct ProjectSettingsRow: View {

    let project     : SidebarProject
    let remote      : String?
    let hasOverrides: Bool
    let isSelected  : Bool
    let onSelect    : () -> Void
    /// Nil where projects cannot be removed.
    let onRemove    : (() -> Void)?

    @State
    private var isHovered = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) { words }
                .buttonStyle(SteadyButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isSelected, let onRemove {
                Button("Remove \(project.name)", systemImage: "trash", action: onRemove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    // The symbol, and not the room around it, ends where the controls below do.
                    .padding(.trailing, SettingsRowMetrics.inset - 6)
                    .help("Remove Project…")
            }
        }
        .background {
            Rectangle()
                .fill(Color.primary.opacity(isSelected ? SettingsInk.selected : isHovered ? SettingsInk.selected / 2 : 0))
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .contextMenu {
            if let onRemove {
                Button("Remove Project…", role: .destructive, action: onRemove)
            }
        }
    }

    private var words: some View {
        let accent = Color(theme.accentColorName)

        return HStack(spacing: 11) {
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
        .contentShape(Rectangle())
    }
}
#endif
