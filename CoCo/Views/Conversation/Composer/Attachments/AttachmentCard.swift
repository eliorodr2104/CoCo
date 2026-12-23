#if os(macOS)
import SwiftUI

/// One attached file as a small picture of itself: an image filling its tile, the first lines of a text,
/// a document's first page, or the file's kind.
struct AttachmentCard: View {

    static let height : CGFloat = 72
    /// Room between a card and the box around it, and so what its corners are concentric to.
    static let inset  : CGFloat = 10

    private static let width : CGFloat = 212
    private static let radius: CGFloat = CoCoRadii.concentric(outer: ComposerBox.cornerRadius, padding: inset)

    let attachment: MessageAttachment
    let preview   : AttachmentPreview
    let onRemove  : () -> Void

    @State
    private var isHovered = false

    @FocusState
    private var isRemoveFocused: Bool

    @Environment(\.editorTypography)
    private var typography

    private var details: String {
        [preview.type, preview.size].compactMap(\.self).joined(separator: " · ")
    }

    private var isPicture: Bool {
        if case .picture = preview.look { true } else { false }
    }

    /// Known before the picture is, so a slow one finds its tile ready.
    private var isTile: Bool {
        isPicture || attachment.kind.isImage
    }

    var body: some View {
        // One view whatever it shows: a bare switch would make a late preview a new card.
        ZStack {
            content
        }
        .frame(width: isTile ? Self.height : Self.width, height: Self.height)
        .background(.primary.opacity(0.06))
        .clipShape(CoCoRadii.shape(Self.radius))
        .overlay {
            CoCoRadii.shape(Self.radius)
                .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
        }
        .overlay(alignment: .topTrailing) {
            removeButton
        }
        .onHover { isHovered = $0 }
        .help("\(attachment.name)\n\(details)")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(attachment.name), \(details)")
    }

    @ViewBuilder
    private var content: some View {
        switch preview.look {
            case .picture(let image):
                Color.clear
                    .overlay {
                        Image(decorative: image, scale: AttachmentThumbnails.scale)
                            .resizable()
                            .scaledToFill()
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(preview.type)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.55), in: Capsule())
                            .padding(5)
                    }
            case .text(let lines):
                excerpt(lines)
            case .page(let image):
                titled {
                    Image(decorative: image, scale: AttachmentThumbnails.scale)
                        .resizable()
                        .scaledToFit()
                        .clipShape(CoCoRadii.shape(4))
                        .overlay {
                            CoCoRadii.shape(4)
                                .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                        }
                        .frame(maxWidth: 56, maxHeight: Self.height - 16)
                }
            case .icon where isTile:
                symbol(size: 22)
            case .icon:
                titled {
                    symbol(size: 20)
                        .frame(width: 44, height: Self.height - 16)
                        .background(.primary.opacity(0.06), in: CoCoRadii.shape(4))
                }
        }
    }

    private func excerpt(_ lines: [AttributedString]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                symbol(size: 11)
                name(lines: 1)
                if let size = preview.size {
                    quiet(size)
                        .fixedSize()
                }
            }
            // Clear of the button.
            .padding(.trailing, 18)

            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .lineLimit(1)
                        .frame(height: 11, alignment: .leading)
                }
            }
            .font(Font(typography.family.nsFont(size: 9) as CTFont))
            .foregroundStyle(.primary.opacity(0.8))
            .accessibilityHidden(true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func titled(@ViewBuilder _ picture: () -> some View) -> some View {
        HStack(spacing: 9) {
            picture()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                name(lines: 2)
                quiet(details)
            }
            .padding(.trailing, 14)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func name(lines: Int) -> some View {
        Text(attachment.name)
            .font(.system(size: 12, weight: .medium))
            .lineLimit(lines)
            .truncationMode(.middle)
    }

    private func quiet(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Color(ComposerBox.quietLabel))
            .lineLimit(1)
    }

    private func symbol(size: CGFloat) -> some View {
        let spec = FileExtensionIcon.spec(
            forExtension: (attachment.name as NSString).pathExtension
        )
        return Image(systemName: preview.isFolder ? "folder" : spec.symbolName)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(Color(nsColor: FileExtensionIcon.color(named: preview.isFolder ? "LangFolder" : spec.colorName)))
            .accessibilityHidden(true)
    }

    private var removeButton: some View {
        Button("Remove \(attachment.name)", systemImage: "xmark", action: onRemove)
            .labelStyle(.iconOnly)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(isPicture ? Color.white : Color.primary)
            .frame(width: 18, height: 18)
            .background(isPicture ? Color.black.opacity(0.55) : Color.primary.opacity(0.1), in: Circle())
            .contentShape(Circle())
            .buttonStyle(.plain)
            .focused($isRemoveFocused)
            .opacity(isHovered || isRemoveFocused ? 1 : 0.6)
            .padding(5)
            .help("Don’t send this file.")
    }
}
#endif
