#if os(macOS)
import SwiftUI

/// AttachmentStrip displays a card for each of the draft’s files and any dismissible attachment notice inside `ComposerBox`.
struct AttachmentStrip: View {

    let attachments    : [MessageAttachment]
    let notice         : String?
    let preview        : (MessageAttachment) -> AttachmentPreview
    let onRemove       : (MessageAttachment) -> Void
    let onDismissNotice: () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var countLabel: String {
        attachments.count == 1
            ? "1 attached file"
            : "\(attachments.count) attached files"
    }

    var body: some View {
        if !attachments.isEmpty || notice != nil {
            VStack(
                alignment: .leading,
                spacing  : 6
            ) {
                if let notice {
                    noticeLine(notice)
                        .padding(.horizontal, ComposerBox.fieldInset)
                }

                if !attachments.isEmpty {
                    ScrollView(
                        .horizontal,
                        showsIndicators: false
                    ) {
                        HStack(spacing: 8) {
                            ForEach(attachments) { attachment in
                                AttachmentCard(
                                    attachment: attachment,
                                    preview   : preview(attachment)
                                ) {
                                    onRemove(attachment)
                                }
                                .transition(cardTransition)
                            }
                        }
                    }
                    .contentMargins(.horizontal, AttachmentCard.inset)
                    // The file just added is the one to see.
                    .defaultScrollAnchor(.trailing, for: .sizeChanges)
                    .accessibilityLabel(countLabel)
                }
            }
            .frame(
                maxWidth : .infinity,
                alignment: .leading
            )
            .padding(
                .top,
                AttachmentCard.inset
            )
            .accessibilityElement(children: .contain)
        }
    }

    /// A file comes up out of the glass that took it in, and sinks back when removed. It moves with the box
    /// that makes room for it, on the same animation.
    private var cardTransition: AnyTransition {
        guard !reducesMotion else { return .opacity }

        return .modifier(active: Sunk(depth: 1), identity: Sunk(depth: 0))
    }

    private struct Sunk: ViewModifier {

        let depth: CGFloat

        func body(content: Content) -> some View {
            content
                .scaleEffect(1 - 0.2 * depth)
                .blur(radius: 8 * depth)
                .opacity(1 - depth)
        }
    }

    private func noticeLine(_ notice: String) -> some View {
        HStack(
            alignment: .firstTextBaseline,
            spacing  : 8
        ) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(notice)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(
                    horizontal: false,
                    vertical  : true
                )
                .frame(
                    maxWidth : .infinity,
                    alignment: .leading
                )

            Button(
                "Dismiss",
                systemImage: "xmark",
                action     : onDismissNotice
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Dismiss this message.")
        }
    }

    /// Returns the SF Symbol representing `kind` on cards and transcript attachment shelves.
    static func symbol(for kind: AttachmentKind) -> String {
        switch kind {
            case .png, .jpeg, .gif, .webp:
                "photo"
            case .pdf:
                "doc.richtext"
            case .text:
                "doc.text"
        }
    }
}
#endif
