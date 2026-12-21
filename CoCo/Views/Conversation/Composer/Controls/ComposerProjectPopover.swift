#if os(macOS)
import SwiftUI

/// ComposerProjectPopover lists existing projects and a folder chooser action inside a Liquid Glass
/// composer popup so selecting a project never spawns `NSPopUpMenuWindow`.
struct ComposerProjectPopover: View {

    static let width       : CGFloat = 240
    static let cornerRadius: CGFloat = CoCoRadii.popover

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

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 2
        ) {
            if !projects.isEmpty {
                ScrollView(.vertical) {
                    VStack(
                        alignment: .leading,
                        spacing  : 2
                    ) {
                        ForEach(projects) { project in
                            projectRow(project)
                        }
                    }
                    .padding(Self.inset)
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
                onClose()
                onChooseFolder()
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
            .buttonStyle(ProjectPopoverRowStyle())
            .padding(Self.inset)
        }
        .frame(width: min(Self.width, max(maxWidth, 160)))
        .fixedSize(
            horizontal: false,
            vertical  : true
        )
    }

    private func projectRow(_ project: SidebarProject) -> some View {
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
        .buttonStyle(ProjectPopoverRowStyle())
    }
}

private struct ProjectPopoverRowStyle: ButtonStyle {

    @State
    private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                .primary.opacity(
                    configuration.isPressed ? 0.14 : (isHovered ? 0.08 : 0)
                ),
                in: ComposerProjectPopover.rowShape
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}
#endif
