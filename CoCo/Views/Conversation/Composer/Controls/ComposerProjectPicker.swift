#if os(macOS)
import SwiftUI

/// ComposerProjectPicker toggles the Liquid Glass project/folder popup inside the composer row
/// for brand-new empty chats.
struct ComposerProjectPicker: View {

    let projectName: String?

    @Binding
    var isPresented: Bool

    @Binding
    var anchorFrame: CGRect

    @State
    private var isHovered: Bool = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let isLit = isHovered || isPresented

        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "folder")
                    .font(
                        .system(
                            size  : 11.5,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(.primary)

                Text(projectName ?? "Choose folder")
                    .font(
                        .system(
                            size  : 12,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Image(systemName: "chevron.right")
                    .font(
                        .system(
                            size  : 9.5,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isPresented ? -90 : 0))
                    .animation(
                        reducesMotion ? nil : .easeInOut(duration: 0.18),
                        value: isPresented
                    )
            }
            .padding(
                .horizontal,
                6
            )
            .frame(height: ComposerBox.controlHeight)
            .background(
                .secondary.opacity(isLit ? 0.16 : 0),
                in: ComposerBox.controlShape
            )
            .contentShape(ComposerBox.controlShape)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering in
            isHovered = hovering
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
        .help("Select the project or working folder for this chat.")
        .accessibilityLabel("Project folder")
        .accessibilityValue(projectName ?? "None selected")
    }
}
#endif
