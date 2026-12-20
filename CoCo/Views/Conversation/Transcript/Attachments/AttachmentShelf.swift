#if os(macOS)
import AppKit
import ImageIO
import Synchronization

/// AttachmentShelf is the files the person attached to a message as its bubble shows them:
/// small, above the words, in a row that wraps. An image or a PDF that can still be read is a thumbnail of itself,
/// a PDF's first page, at most `longSide` points on its long side with its proportions kept; any other file, and
/// one that is gone or cannot be read, is a chip with its kind's symbol and its name, as the composer shows a
/// draft's files (`AttachmentStrip`). A click on either opens the file in the preview pane.
///
/// It is made while the row is prepared, off the main thread, and reads only whether each copy is there and, for
/// a thumbnail, its size from the file's header. The pictures are made apart and later (`AttachmentThumbnails`),
/// so a shelf never waits for them. With the switch off there is no shelf: the files are lines of the message's
/// text (`MessageSnapshot.shownText`), as before.
nonisolated struct AttachmentShelf: Sendable, Hashable {

    /// One attached file on the shelf.
    struct Tile: Sendable, Hashable {

        enum Look: Sendable, Hashable {

            /// A small picture of the file.
            case thumbnail

            /// The kind's symbol and the name, on a capsule.
            case chip
        }

        let attachment: MessageAttachment

        /// The copy CoCo keeps of the file (`MessageAttachment.file`).
        let url: URL

        let look: Look

        /// The tile's size, in points.
        let size: CGSize

        var name: String { attachment.name }

        init(
            attachment: MessageAttachment,
            url       : URL,
            look      : Look,
            size      : CGSize
        ) {
            self.attachment = attachment
            self.url        = url
            self.look       = look
            self.size       = size
        }

        /// The tile of `attachment`, whose copy is in `folder`: a thumbnail when its kind has one and its copy
        /// can be read inside `folder`, else a chip. It asks the disk now; a shelf asks it once per attachment
        /// (`AttachmentShelf.tile(_:in:)`).
        init(
            _ attachment: MessageAttachment,
            in folder   : URL
        ) {
            let url = folder.appending(path: attachment.file, directoryHint: .notDirectory)
            self.attachment = attachment
            self.url        = url
            // A stored name that leads out of the folder (`..`, a link) is no copy of CoCo's: nothing of it is read.
            if AttachmentShelf.hasThumbnail(attachment.kind),
               AttachmentShelf.isContained(url, within: folder),
               let pixels = AttachmentShelf.pixelSize(of: url, kind: attachment.kind) {
                look = .thumbnail
                size = AttachmentShelf.thumbnailSize(pixels)
            } else {
                look = .chip
                size = CGSize(width: AttachmentShelf.chipWidth(attachment.name), height: AttachmentShelf.chipHeight)
            }
        }
    }

    let tiles: [Tile]

    // MARK: Sizes

    /// A thumbnail's long side at most, and its short side at least, in points.
    static let longSide    : CGFloat = 140
    static let shortestSide: CGFloat = 48

    /// The room between two tiles, beside each other and between two lines.
    static let gap: CGFloat = 8

    /// A chip, as the composer's: its text size, its height, the room inside it, its symbol and its widest.
    static let chipPointSize: CGFloat = 12
    static let chipHeight   : CGFloat = 24
    static let chipPadding  : CGFloat = 8
    static let symbolSide   : CGFloat = 14
    static let symbolGap    : CGFloat = 5
    static let chipWidest   : CGFloat = 220

    /// The corner radius of a thumbnail, as the transcript's other inset surfaces (a quote, a tool card).
    static let cornerRadius: CGFloat = 8

    /// The shelf of `item` when it is a person's message that attached files, their copies in `folder`; nil for
    /// any other row.
    init?(
        of item  : TranscriptItem,
        in folder: URL
    ) {
        guard case .personMessage = item.kind, !item.attachments.isEmpty else { return nil }
        tiles = item.attachments.map { Self.tile($0, in: folder) }
    }

    /// The tile of `attachment` in `folder`, made once: whether its copy is there, its size and its chip's width are
    /// asked of the disk and of TextKit the first time a row shows it, not at each update of a conversation that is
    /// streaming, which prepares every row again. A copy is never rewritten, so what was read stays true until the
    /// row's message changes, which is a new attachment.
    static func tile(
        _ attachment: MessageAttachment,
        in folder   : URL
    ) -> Tile {
        let key = TileKey(attachment: attachment, folder: folder)
        if let known = tiles.withLock({ $0[key] }) { return known }

        let made = Tile(attachment, in: folder)
        tiles.withLock { $0[key] = made }
        return made
    }

    private struct TileKey: Hashable {
        let attachment: MessageAttachment
        let folder    : URL
    }

    private static let tiles = Mutex<[TileKey: Tile]>([:])

    static func isContained(_ url: URL, within folder: URL) -> Bool {
        let base = folder.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        let candidate = url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        let prefix = base.hasSuffix("/") ? base : base + "/"
        return candidate.hasPrefix(prefix)
    }

    init(tiles: [Tile]) {
        self.tiles = tiles
    }

    /// The kinds shown as a picture of themselves: the images and a PDF. Text is a chip.
    static func hasThumbnail(_ kind: AttachmentKind) -> Bool {
        kind.isImage || kind == .pdf
    }

    /// The block the shelf is in the row's text: the first, with no text of its own.
    var block: PreparedBlock {
        PreparedBlock(id: PreparedBlock.ID(offset: -1, part: 0), kind: .attachments(self))
    }

    /// Where each tile sits from the shelf's top-left, in a row at most `width` wide: side by side, `gap` apart, on
    /// a new line when the next would not fit, each centred on its line's height. A tile wider than the row is
    /// narrowed to it.
    func frames(width: CGFloat) -> [CGRect] {
        let room = max(1, width.rounded(.down))
        var frames: [CGRect] = []
        var lineStart = 0
        var x: CGFloat = 0, y: CGFloat = 0

        func endLine() {
            let height = frames[lineStart...].map(\.height).max() ?? 0
            for index in lineStart..<frames.count {
                frames[index].origin.y = y + ((height - frames[index].height) / 2).rounded()
            }
            y        += height + Self.gap
            lineStart = frames.count
            x         = 0
        }
        for tile in tiles {
            let width = min(tile.size.width, room)
            if frames.count > lineStart, x + width > room { endLine() }
            frames.append(CGRect(x: x, y: 0, width: width, height: tile.size.height))
            x += width + Self.gap
        }
        if frames.count > lineStart { endLine() }
        return frames
    }

    /// The room the shelf takes in a row at most `width` wide, which the row measures it at.
    func size(width: CGFloat) -> CGSize {
        let frames = frames(width: width)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    /// A thumbnail's size for a picture `pixels` big: its long side `longSide`, or its own size when smaller, a
    /// point a pixel, and neither side under `shortestSide`, in whole points.
    static func thumbnailSize(_ pixels: CGSize) -> CGSize {
        let scale = min(longSide / max(pixels.width, pixels.height, 1), 1)
        return CGSize(
            width : max(shortestSide, (pixels.width * scale).rounded()),
            height: max(shortestSide, (pixels.height * scale).rounded())
        )
    }

    /// The width of the chip that shows `name`: the symbol, the name on one line and the room around them, at most
    /// `chipWidest`.
    static func chipWidth(_ name: String) -> CGFloat {
        if let known = chipWidths.withLock({ $0[name] }) { return known }

        let words = RowPreparation.measure(
            NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: chipPointSize)]),
            width       : chipWidest,
            maximumLines: 1
        ).width
        let width = min(chipWidest, 2 * chipPadding + symbolSide + symbolGap + words).rounded(.up)
        chipWidths.withLock { $0[name] = width }
        return width
    }

    /// The width measured for each name, kept like `sizes`: a name is measured once.
    private static let chipWidths = Mutex<[String: CGFloat]>([:])

    // MARK: Reading the files

    /// The size of the picture in the file at `url`, in pixels for an image as it shows upright and in points for a
    /// PDF's first page; nil when the file is gone or cannot be read. Only the file's header is read. A copy is never
    /// rewritten, so a size read once is kept, and a shelf asks whether the file is there once (`tile(_:in:)`).
    static func pixelSize(
        of url: URL,
        kind  : AttachmentKind
    ) -> CGSize? {
        guard FileManager.default.isReadableFile(atPath: url.path(percentEncoded: false)) else { return nil }
        if let known = sizes.withLock({ $0[url] }) { return known }

        guard let read = kind == .pdf ? pageSize(of: url) : imageSize(of: url) else { return nil }
        sizes.withLock { $0[url] = read }
        return read
    }

    private static let sizes = Mutex<[URL: CGSize]>([:])

    private static func imageSize(of url: URL) -> CGSize? {
        guard let source     = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width      = properties[kCGImagePropertyPixelWidth] as? Int,
              let height     = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { return nil }
        // An orientation from 5 to 8 turns the picture a quarter: it shows taller than it is stored.
        let isTurned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return isTurned ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    private static func pageSize(of url: URL) -> CGSize? {
        guard let page = CGPDFDocument(url as CFURL)?.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        guard box.width > 0, box.height > 0 else { return nil }
        return page.rotationAngle % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
    }

    // MARK: The message's words

    /// `item` with the words of its message alone, which the bubble shows under its shelf: its text without the
    /// line each file has with the switch off (`MessageAttachment.shown`). Any other row comes back as it is.
    static func words(of item: TranscriptItem) -> TranscriptItem {
        guard case .personMessage(let text, let delivery, let badge) = item.kind, !item.attachments.isEmpty
        else { return item }

        let lines  = item.attachments.map(\.line).joined(separator: "\n") as NSString
        let shown  = text as NSString
        let suffix = "\n\n" + (lines as String)
        let words: String
        if shown.isEqual(to: lines as String) {
            words = ""
        } else if shown.hasSuffix(suffix) {
            words = shown.substring(to: shown.length - (suffix as NSString).length)
        } else {
            return item
        }
        return item.with(kind: .personMessage(text: words, delivery: delivery, badge: badge))
    }

    // MARK: Actions

    /// The tile `tile` of the shelf in the block at `block` of `text`, when there is one.
    static func tile(
        _ tile   : Int,
        of block : Int,
        in text  : PreparedText
    ) -> Tile? {
        guard text.blocks.indices.contains(block), case .attachments(let shelf) = text.blocks[block].kind,
              shelf.tiles.indices.contains(tile)
        else { return nil }
        return shelf.tiles[tile]
    }

    /// What VoiceOver and the keyboard call opening a tile: "Preview report.pdf".
    static func actionName(
        _ tile  : Int,
        of block: Int,
        in text : PreparedText
    ) -> String {
        self.tile(tile, of: block, in: text).map { "Preview \($0.name)" } ?? "Preview file"
    }

    /// The row's actions for the shelf in the block at `block`: one for each tile, in order.
    func actions(block: Int) -> [RowAction] {
        tiles.indices.map { .openAttachment(block: block, tile: $0) }
    }
}
#endif
