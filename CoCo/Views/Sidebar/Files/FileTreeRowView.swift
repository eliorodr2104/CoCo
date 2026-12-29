#if os(macOS)
import SwiftUI

/// A file or a folder in the sidebar, behind the lines of the folders it is in. The one that is open in the editor has
/// the fill of an open chat, and all of the line is a button.
struct FileTreeRowView: View {

    nonisolated static let height: CGFloat = 28

    /// How much further in each folder is than the one it is in.
    private static let step: CGFloat = 18
    /// Between the edge of the fill and the icon.
    private static let inset: CGFloat = 5
    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    let row       : FileTreeRow
    /// The folder it is in, where the lines do not tell: for a file that was searched for.
    var folder    : String?
    let isSelected: Bool
    /// Of the agent that is at the file, or at one in a folder that is closed.
    var light     : HunkGlow.Light?
    /// Opens the file for good, or folds the folder.
    let onPress   : () -> Void
    /// The second of two clicks on a file, whose first may have taken the tab that was shown.
    let onSecondClick: () -> Void
    /// One click: opens the file in the tab that is shown, or in one of its own where the settings say so, or folds the
    /// folder.
    let onGlance  : () -> Void
    let menu      : FileTreeContextMenu

    @State
    private var isHovered = false

    /// What is written in the field of a draft, for its icon to be of the file it will be.
    @State
    private var typed = ""

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var node: FileTreeNode { row.node }

    /// Only a mouse event has a count of clicks: to ask another for it is an exception.
    private static var isSecondClick: Bool {
        guard let event = NSApplication.shared.currentEvent, event.type == .leftMouseUp else { return false }

        return event.clickCount == 2
    }

    private var fillOpacity: Double {
        if isSelected { return appearsActive ? SidebarInk.selectedFill : 0.07 }

        return isHovered ? 0.05 : 0
    }

    private var isDraft: Bool { menu.model.draft?.node.path == node.path }

    private var isRenaming: Bool { menu.model.renaming == node.path || isDraft }

    private var name: String { (menu.model.path(of: node) as NSString).lastPathComponent }

    var body: some View {
        Group {
            if isRenaming {
                field
            } else {
                button
            }
        }
        .onHover { isHovered = $0 }
    }

    private var field: some View {
        HStack(spacing: 0) {
            mark.accessibilityHidden(true)
            SidebarProjectNameField(
                name       : node.name,
                font       : .system(size: 13),
                label      : node.isFolder ? "Folder name" : "File name",
                selected   : Self.selectedLength(of: node),
                // What is not there yet is made by Return alone.
                keepsOnBlur: !isDraft,
                onChange   : isDraft ? { typed = $0 } : nil
            ) { name in
                Task { await menu.model.endRename(node, to: name) }
            }
            .padding(.trailing, SidebarMetrics.rowPadding)
        }
        .padding(.leading, SidebarMetrics.rowPadding + CGFloat(row.depth) * Self.step)
        .frame(height: Self.height)
        .background(alignment: .leading) { rails }
    }

    /// A file's name without its extension, so that writing over it keeps what kind of file it is.
    nonisolated static func selectedLength(of node: FileTreeNode) -> Int {
        (node.isFolder ? node.name : (node.name as NSString).deletingPathExtension).utf16.count
    }

    private var mark: some View {
        icon
            .frame(width: SidebarMetrics.rail)
            .overlay(alignment: .bottomTrailing) {
                AgentDot(light: light)
                    .offset(x: 1, y: 2.5)
            }
            .padding(.trailing, SidebarMetrics.railGap - 1)
    }

    private var button: some View {
        // One place for both clicks, told apart by the event: the first waits for no second, and the second is no glance.
        Button {
            if !node.isFolder, Self.isSecondClick { onSecondClick() } else { onGlance() }
        } label: {
            HStack(spacing: 0) {
                mark
                Text(name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(node.isHidden ? AnyShapeStyle(SidebarInk.quiet) : AnyShapeStyle(.primary))
                    .truncationMode(.middle)
                    .background {
                        // Under the pointer is the only place for a press, and nothing lies over it there.
                        if isHovered {
                            DeepPressReader { menu.model.renaming = node.path }
                        }
                    }
                    .layoutPriority(1)
                Spacer(minLength: 6)
                if let folder, !folder.isEmpty {
                    Text(folder)
                        .font(.system(size: 11))
                        .foregroundStyle(SidebarInk.quiet)
                        .truncationMode(.head)
                }
                if node.isFolder {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                        .animation(reducesMotion ? nil : .easeInOut(duration: 0.2), value: row.isExpanded)
                        .frame(width: SidebarMetrics.rail)
                }
            }
            .lineLimit(1)
            .padding(.leading, Self.inset)
            .padding(.trailing, SidebarMetrics.rowPadding)
            .frame(maxHeight: .infinity)
            .background(Color.primary.opacity(fillOpacity), in: Self.shape)
            .overlay {
                if isSelected {
                    Self.shape.strokeBorder(Color.primary.opacity(0.08))
                }
            }
            .contentShape(.focusEffect, Self.shape)
            .padding(.vertical, 1)
            .padding(.leading, SidebarMetrics.rowPadding + CGFloat(row.depth) * Self.step - Self.inset)
            .frame(height: Self.height)
            .background(alignment: .leading) { rails }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onKeyPress(.return) {
            onPress()
            return .handled
        }
        .help(folder.map { $0.isEmpty ? name : "\($0)/\(name)" } ?? name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(
            [node.isFolder ? (row.isExpanded ? "Expanded" : "Collapsed") : folder, AgentDot.words(for: light)]
                .compactMap(\.self).joined(separator: ", ")
        )
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onGlance)
        .accessibilityActions { menu }
        .contextMenu { menu }
    }

    /// The lines of the folders it is in, each under the icon of its folder.
    private var rails: some View {
        HStack(spacing: 0) {
            ForEach(row.trunks.indices, id: \.self) { level in
                Group {
                    if level == row.trunks.count - 1 {
                        TreeRail(kind: .leaf(isLast: !row.trunks[level]))
                    } else if row.trunks[level] {
                        TreeRail(kind: .trunk)
                    } else {
                        Color.clear
                    }
                }
                // Up to the icon, and not under it.
                .frame(width: Self.step - 1, alignment: .leading)
                .clipped()
                .padding(.trailing, 1)
            }
        }
        .padding(.leading, SidebarMetrics.rowPadding)
    }

    /// The icon of a file by its name, or by the one that is being written for it.
    nonisolated static func iconSpec(forName name: String) -> FileExtensionIcon.Spec {
        // Trimmed as the name of the file will be.
        FileExtensionIcon.spec(forExtension: (name.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).pathExtension)
    }

    private var icon: some View {
        let spec = Self.iconSpec(forName: isDraft ? typed : name)

        return Image(systemName: node.isFolder ? "folder" : spec.symbolName)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color(nsColor: FileExtensionIcon.color(named: node.isFolder ? "LangFolder" : spec.colorName)))
            .opacity(node.isHidden ? 0.7 : 1)
            .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
            // Only a draft's kind changes under the eye.
            .animation(isDraft && !reducesMotion ? .snappy(duration: 0.2) : nil, value: spec)
    }
}
#endif
