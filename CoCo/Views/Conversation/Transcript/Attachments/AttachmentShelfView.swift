#if os(macOS)
import AppKit

/// AttachmentShelfView draws a message's shelf of files (`AttachmentShelf`) at the top of its bubble, at the frames
/// the shelf's layout gave its tiles, and asks for a tile's file in the preview pane on a click.
///
/// A thumbnail shows its picture once `AttachmentThumbnails` (the transcript's) has made it, on a quiet ground with its kind's symbol
/// until then, rounded and edged as the tool line's pictures are; a chip is the composer's (`AttachmentStrip`). It
/// draws in `draw(_:)`, so an offscreen drawing of the window holds it too. The row's actions and accessibility
/// elements speak for it (`TranscriptRowView+Attachments`) and its keyboard focus is drawn here, so it is no
/// accessibility element of its own.
@MainActor
final class AttachmentShelfView: NSView {

    /// Called with a tile's index on a click.
    var onOpen: ((Int) -> Void)?

    /// The tile the keyboard has reached among the row's actions, outlined; nil for none.
    var focusedTile: Int? { didSet { if focusedTile != oldValue { needsDisplay = true } } }

    private(set) var shelf  = AttachmentShelf(tiles: [])
    private(set) var frames : [CGRect] = []

    /// Makes and keeps the pictures, the app's (`controller.thumbnails`); nil in a view made without one, whose
    /// thumbnails keep their quiet ground.
    private let thumbnails: AttachmentThumbnails?

    override var isFlipped: Bool { true }

    init(thumbnails: AttachmentThumbnails?) {
        self.thumbnails = thumbnails
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows `shelf` with its tiles at `frames`, in this view's coordinates, and asks for the pictures it has none of.
    func show(
        _ shelf  : AttachmentShelf,
        at frames: [CGRect]
    ) {
        guard shelf != self.shelf || frames != self.frames else { return }
        self.shelf  = shelf
        self.frames = frames
        requestPictures()
        removeAllToolTips()
        for (tile, frame) in zip(shelf.tiles, frames) {
            _ = addToolTip(frame, owner: "\(tile.name), \(tile.attachment.kind.label)" as NSString, userData: nil)
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    /// Asks for the picture of each thumbnail that has none; what an earlier shelf of this view waited for is dropped.
    private func requestPictures() {
        guard let thumbnails else { return }
        thumbnails.cancel(owner: self)
        for (tile, frame) in zip(shelf.tiles, frames) where tile.look == .thumbnail {
            _ = thumbnails.picture(of: tile.url, size: frame.size, owner: self) { [weak self] in self?.needsDisplay = true }
        }
    }

    /// A row scrolled out of the window stops waiting for its pictures; one that comes back asks again.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { thumbnails?.cancel(owner: self) } else { requestPictures() }
    }

    /// The tile the keyboard reached, from the row's focused action.
    func focus(_ action: RowAction?) {
        if case .openAttachment(_, let tile)? = action { focusedTile = tile } else { focusedTile = nil }
    }

    /// The index of the tile at `point`, in this view's coordinates, or nil between tiles.
    func tile(at point: CGPoint) -> Int? {
        frames.firstIndex { $0.contains(point) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        for (index, (tile, frame)) in zip(shelf.tiles, frames).enumerated() where frame.intersects(dirtyRect) {
            switch tile.look {
            case .thumbnail: drawThumbnail(tile, in: frame)
            case .chip:      drawChip(tile, in: frame)
            }
            guard focusedTile == index else { continue }
            // Focus is an outline, so it reads without colour (§3.3).
            let radius = tile.look == .chip ? frame.height / 2 + 3 : AttachmentShelf.cornerRadius + 2
            let ring   = NSBezierPath(roundedRect: frame.insetBy(dx: -3, dy: -3), xRadius: radius, yRadius: radius)
            NSColor.keyboardFocusIndicatorColor.setStroke()
            ring.lineWidth = 2
            ring.stroke()
        }
    }

    private func drawThumbnail(_ tile: AttachmentShelf.Tile, in frame: CGRect) {
        let radius = AttachmentShelf.cornerRadius
        let path   = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)
        if let picture = thumbnails?.made(of: tile.url, size: frame.size), picture.size.width > 0, picture.size.height > 0 {
            // Filled, centred: a picture narrowed to a tight row, or held to the shortest side, loses its edges.
            let scale = max(frame.width / picture.size.width, frame.height / picture.size.height)
            let drawn = CGRect(
                x     : frame.midX - picture.size.width * scale / 2,
                y     : frame.midY - picture.size.height * scale / 2,
                width : picture.size.width * scale,
                height: picture.size.height * scale
            )
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            picture.draw(in: drawn, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        } else {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            path.fill()
            if let image = symbol(for: tile, pointSize: 18, color: .tertiaryLabelColor) {
                image.draw(in: CGRect(
                    x     : (frame.midX - image.size.width / 2).rounded(),
                    y     : (frame.midY - image.size.height / 2).rounded(),
                    width : image.size.width,
                    height: image.size.height
                ))
            }
        }
        // The worker bubble's hairline edge, so a dark picture keeps its outline on the bubble.
        NSColor.labelColor.withAlphaComponent(0.07).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func drawChip(_ tile: AttachmentShelf.Tile, in frame: CGRect) {
        let capsule = NSBezierPath(roundedRect: frame, xRadius: frame.height / 2, yRadius: frame.height / 2)
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        capsule.fill()

        var x = frame.minX + AttachmentShelf.chipPadding
        if let image = symbol(for: tile, pointSize: AttachmentShelf.chipPointSize, color: .secondaryLabelColor) {
            let side = AttachmentShelf.symbolSide
            let fit  = min(side / max(image.size.width, 1), side / max(image.size.height, 1), 1)
            let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            image.draw(in: CGRect(
                x     : (x + (side - size.width) / 2).rounded(),
                y     : (frame.midY - size.height / 2).rounded(),
                width : size.width,
                height: size.height
            ))
        }
        x += AttachmentShelf.symbolSide + AttachmentShelf.symbolGap

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingMiddle
        let name = NSAttributedString(string: tile.name, attributes: [
            .font           : NSFont.systemFont(ofSize: AttachmentShelf.chipPointSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle : paragraph,
        ])
        let height = name.size().height.rounded(.up)
        name.draw(
            with   : CGRect(x: x, y: (frame.midY - height / 2).rounded(), width: max(0, frame.maxX - AttachmentShelf.chipPadding - x),
                            height: height),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
    }

    /// The tile's kind as the composer's chip shows it, at `pointSize` in `color`.
    private func symbol(for tile: AttachmentShelf.Tile, pointSize: CGFloat, color: NSColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        return NSImage(systemSymbolName: AttachmentStrip.symbol(for: tile.attachment.kind), accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
    }

    // MARK: Pointer

    /// A click opens a file even when the conversation's window is not the key one.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard event.clickCount == 1, let index = tile(at: point) else { return super.mouseDown(with: event) }
        onOpen?(index)
    }

    override func resetCursorRects() {
        for frame in frames { addCursorRect(frame, cursor: .pointingHand) }
    }
}
#endif
