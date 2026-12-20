#if os(macOS)
import SwiftUI

/// AttachmentStrip displays draft attachment chips and any dismissible attachment notice inside `ComposerBox`.
struct AttachmentStrip: View {

    let attachments    : [MessageAttachment]
    let notice         : String?
    let onRemove       : (MessageAttachment) -> Void
    let onDismissNotice: () -> Void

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
                }

                if !attachments.isEmpty {
                    ScrollView(
                        .horizontal,
                        showsIndicators: false
                    ) {
                        HStack(spacing: 6) {
                            ForEach(attachments) { attachment in
                                chip(attachment)
                            }
                        }
                    }
                    .accessibilityLabel(countLabel)
                }
            }
            .frame(
                maxWidth : .infinity,
                alignment: .leading
            )
            .padding(
                .horizontal,
                ComposerBox.fieldInset
            )
            .padding(
                .top,
                12
            )
            .accessibilityElement(children: .contain)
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

    private func chip(_ attachment: MessageAttachment) -> some View {
        HStack(spacing: 5) {
            Image(systemName: Self.symbol(for: attachment.kind))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(attachment.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .help("\(attachment.name), \(attachment.kind.label)")

            Button(
                "Remove \(attachment.name)",
                systemImage: "xmark"
            ) {
                onRemove(attachment)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Don’t send this file.")
        }
        .font(.system(size: 12))
        .padding(
            .horizontal,
            8
        )
        .padding(
            .vertical,
            4
        )
        .frame(maxWidth: 220)
        .background(
            Color.primary.opacity(0.06),
            in: Capsule()
        )
    }

    /// Returns the SF Symbol representing `kind` on chips and transcript attachment shelves.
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
