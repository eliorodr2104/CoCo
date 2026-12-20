#if os(macOS)
import SwiftUI

/// ConversationModelRow renders one selectable model entry with an optional detail line and checkmark.
///
/// The row draws no hover state of its own: its list moves a single highlight with both the
/// pointer and the keyboard, so the checkmark alone marks the selected model.
struct ConversationModelRow: View {

    let title        : String
    var subtitle     : String? = nil
    var heading      : String? = nil
    let isSelected   : Bool
    var isHighlighted: Bool = false
    let choose       : () -> Void

    private var accessibilityText: String {
        [title, heading, subtitle]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    var body: some View {
        Button(action: choose) {
            HStack {
                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(title)
                        .foregroundStyle(.primary)

                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .truncationMode(.tail)

                Spacer(minLength: 8)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(heading == nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                }
            }
            .padding(
                .horizontal,
                10
            )
            .frame(
                maxWidth : .infinity,
                minHeight: subtitle != nil ? 40 : (heading != nil ? 32 : 30),
                alignment: .leading
            )
            .background(
                .quaternary.opacity(isHighlighted ? 0.8 : 0),
                in: CoCoRadii.shape(CoCoRadii.control)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
#endif
