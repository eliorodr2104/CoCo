#if os(macOS)
import CoreGraphics
import Foundation

/// What a draft's card shows of an attached file, read once from the file itself.
nonisolated struct AttachmentPreview: Sendable {

    enum Look: Sendable {

        /// An image, cropped to fill its card.
        case picture(CGImage)
        /// The first page of a document, shown whole.
        case page(CGImage)
        /// The first lines of a text, coloured as code when it is.
        case text([AttributedString])
        /// Nothing to show but what kind of file it is.
        case icon
    }

    let look: Look
    /// The kind of file in a word or two, such as `Swift`, `PDF` or `Folder`.
    let type: String
    /// `248 KB`, or `12 items` for a folder. `nil` when it is not known.
    let size: String?
    var isFolder = false

    /// What can be told of a file without reading it.
    init(_ attachment: MessageAttachment) {
        self.init(
            look: .icon,
            type: Self.type(ofFileNamed: attachment.name),
            size: Self.size(ofBytes: attachment.byteCount)
        )
    }

    init(
        look    : Look,
        type    : String,
        size    : String?,
        isFolder: Bool = false
    ) {
        self.look     = look
        self.type     = type
        self.size     = size
        self.isFolder = isFolder
    }

    static func type(ofFileNamed name: String) -> String {
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty else { return "File" }

        let known = CodeLanguageStyle.spec(for: ext).displayName
        return known.lowercased() == ext.lowercased() && known.count <= 4 && known != "Go" ? known.uppercased() : known
    }

    static func size(ofBytes count: Int) -> String? {
        count > 0 ? count.formatted(.byteCount(style: .file)) : nil
    }
}
#endif
