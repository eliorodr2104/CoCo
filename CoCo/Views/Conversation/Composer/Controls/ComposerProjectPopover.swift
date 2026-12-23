#if os(macOS)
import SwiftUI

/// ComposerProjectPopover lists existing projects and a folder chooser action inside a Liquid Glass
/// panel of the composer so selecting a project never spawns `NSPopUpMenuWindow`.
struct ComposerProjectPopover: View {

    static let width       : CGFloat = 240
    static let cornerRadius: CGFloat = ComposerBox.cornerRadius

    private static let inset: CGFloat = 6

    /// Rows nest in the popup's own corners.
    fileprivate static let rowShape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: cornerRadius, padding: inset)
    )

    let projects         : [SidebarProject]
    let selectedProjectID: UUID?
    let maxWidth         : CGFloat
    let maxHeight        : CGFloat
    let onSelectProject  : (UUID) -> Void
    let onChooseFolder   : () -> Void
    let onClose          : () -> Void

    /// The row the arrow keys are on: a project, or the folder chooser after the last one.
    @State
    private var highlighted: Int?

    @FocusState
    private var isFocused: Bool

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 2
        ) {
            if !projects.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(
                            alignment: .leading,
                            spacing  : 2
                        ) {
                            ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                                projectRow(project, isHighlighted: highlighted == index)
                                    .id(index)
                            }
                        }
                        .padding(Self.inset)
                    }
                    .onChange(of: highlighted) {
                        proxy.scrollTo(highlighted)
                    }
                }
                .frame(maxHeight: min(maxHeight - 52, 240))
                .fixedSize(
                    horizontal: false,
                    vertical  : true
                )

                Divider()
                    .opacity(0.6)
                    .padding(
                        .horizontal,
                        8
                    )
            }

            Button {
                chooseFolder()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.badge.plus")
                        .font(
                            .system(
                                size  : 12.5,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(.primary)
                        .frame(width: 16)

                    Text("Choose Folder…")
                        .font(
                            .system(
                                size  : 12.5,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(.primary)

                    Spacer(minLength: 0)
                }
                .padding(
                    .horizontal,
                    10
                )
                .padding(
                    .vertical,
                    7
                )
                .frame(maxWidth: .infinity)
                .contentShape(Self.rowShape)
            }
            .buttonStyle(ProjectPopoverRowStyle(isHighlighted: highlighted == projects.count))
            .padding(Self.inset)
        }
        .frame(width: min(Self.width, max(maxWidth, 160)))
        .fixedSize(
            horizontal: false,
            vertical  : true
        )
        // Editing focus: the plain kind needs the system's keyboard navigation turned on.
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .return]) { press in
            handleKeyPress(press.key)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Projects")
        .accessibilityAddTraits(.isModal)
        .task {
            isFocused = true
        }
    }

    private func handleKeyPress(_ key: KeyEquivalent) -> KeyPress.Result {
        guard key == .return else {
            highlighted = Self.row(
                after  : highlighted ?? projects.firstIndex { $0.id == selectedProjectID },
                step   : key == .downArrow ? 1 : -1,
                through: projects.count
            )
            return .handled
        }
        guard let highlighted else { return .ignored }

        if projects.indices.contains(highlighted) {
            onSelectProject(projects[highlighted].id)
            onClose()
        } else {
            chooseFolder()
        }
        return .handled
    }

    /// The row the arrow keys move to, going around at both ends. `last` is the folder chooser.
    nonisolated static func row(
        after current: Int?,
        step         : Int,
        through last : Int
    ) -> Int {
        guard let current else { return step > 0 ? 0 : last }

        return (current + step + last + 1) % (last + 1)
    }

    private func chooseFolder() {
        onClose()
        onChooseFolder()
    }

    private func projectRow(
        _ project    : SidebarProject,
        isHighlighted: Bool
    ) -> some View {
        let isSelected = project.id == selectedProjectID

        return Button {
            onSelectProject(project.id)
            onClose()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .font(
                        .system(
                            size  : 12,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(.primary)
                    .frame(width: 16)

                Text(project.name)
                    .font(
                        .system(
                            size  : 12.5,
                            weight: isSelected ? .semibold : .regular
                        )
                    )
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(
                            .system(
                                size  : 11,
                                weight: .semibold
                            )
                        )
                        .foregroundStyle(.tint)
                }
            }
            .padding(
                .horizontal,
                10
            )
            .padding(
                .vertical,
                7
            )
            .frame(maxWidth: .infinity)
            .contentShape(Self.rowShape)
        }
        .buttonStyle(ProjectPopoverRowStyle(isHighlighted: isHighlighted))
    }
}

private struct ProjectPopoverRowStyle: ButtonStyle {

    let isHighlighted: Bool

    @State
    private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                .secondary.opacity(
                    configuration.isPressed ? 0.32 : (isHovered || isHighlighted ? 0.22 : 0)
                ),
                in: ComposerProjectPopover.rowShape
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
#endif
