#if os(macOS)
import SwiftUI

/// Floating Liquid Glass approval banner shown above the composer when an ACP agent requests
/// permission to execute a tool call.
struct ACPPermissionBanner: View {

    let request : ACPPermissionRequest
    let onChoose: (String?) -> Void

    @Environment(\.cocoTheme)
    private var theme

    private var iconName: String {
        switch request.toolCall?.kind {
        case .read, .search:          "doc.text"
        case .edit, .delete, .move:   "square.and.pencil"
        case .execute:                "terminal"
        default:                      "hammer"
        }
    }

    private var titleText: String {
        if let title = request.toolCall?.title, !title.isEmpty {
            return title
        }
        return "Permission requested"
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 10
        ) {
            HStack(
                alignment: .firstTextBaseline,
                spacing  : 8
            ) {
                Image(systemName: iconName)
                    .font(
                        .system(
                            size  : 12.5,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(.orange)

                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text("Approval required")
                        .font(
                            .system(
                                size  : 12,
                                weight: .semibold
                            )
                        )
                        .foregroundStyle(.primary)

                    Text(titleText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)
            }

            HStack(spacing: 8) {
                Spacer(minLength: 0)

                Button("Cancel") {
                    onChoose(nil)
                }
                .buttonStyle(.bordered)

                // What refuses first, what allows last, as in the transcript's own request.
                ForEach(request.options.filter { !$0.allows } + request.options.filter(\.allows)) { option in
                    let button = Button(option.name) {
                        onChoose(option.optionID)
                    }
                    if option.allows {
                        button.buttonStyle(.borderedProminent)
                    } else {
                        button.buttonStyle(.bordered)
                    }
                }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: ConversationLayout.columnWidth)
        .liquidGlassSurface(
            in  : CoCoRadii.shape(CoCoRadii.card),
            tint: ComposerBox.glassTint(theme)
        )
        .padding(
            .horizontal,
            16
        )
    }
}
#endif
