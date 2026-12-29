#if os(macOS)
import SwiftUI

/// A project to look at the settings of: whether its folder is there, and whether it does anything its own way.
struct ProjectSettingsRow: View {

    let project     : SidebarProject
    let link        : ProjectLink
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
                .help(link.details.joined(separator: "\n"))
                .accessibilityLabel(Self.spokenLabel(name: project.name, link: link, hasOverrides: hasOverrides))
                .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isSelected, let onRemove {
                ProjectListButton(
                    title : "Remove \(project.name)",
                    symbol: "trash",
                    help  : "Remove Project…",
                    action: onRemove
                )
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
                Button("Remove Project…", systemImage: "trash", role: .destructive, action: onRemove)
            }
        }
    }

    private var words: some View {
        HStack(spacing: 11) {
            Image(systemName: link.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(link.color?.legible(in: colorScheme, on: theme) ?? SettingsInk.quiet)
                .frame(width: 18)

            Text(project.name)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            if hasOverrides {
                StatusPill(title: "Overrides", color: Color(theme.accentColorName))
            }
        }
        .settingsBlock()
        .frame(minHeight: SettingsRowMetrics.minHeight)
        .contentShape(Rectangle())
    }

    /// The whole row, for VoiceOver: the sign says nothing without its colour and its tooltip.
    static func spokenLabel(
        name        : String,
        link        : ProjectLink,
        hasOverrides: Bool
    ) -> String {
        ([name] + link.details + (hasOverrides ? ["Overrides"] : [])).joined(separator: ", ")
    }
}
#endif
