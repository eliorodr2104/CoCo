#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// The block of the row that holds its shelf of files and the shelf, when it has one: only a person's message
    /// with files does.
    static func attachments(in row: PreparedRow) -> (index: Int, shelf: AttachmentShelf)? {
        for (index, block) in row.text.blocks.enumerated() {
            if case .attachments(let shelf) = block.kind, row.geometry.blocks.indices.contains(index) { return (index, shelf) }
        }
        return nil
    }

    /// One view over the row's shelf of files, at its block at the top of the bubble; none for a row without one.
    func showAttachments(_ row: PreparedRow) {
        guard let found = Self.attachments(in: row) else {
            attachmentShelf?.removeFromSuperview()
            attachmentShelf = nil
            return
        }
        let view = attachmentShelf ?? AttachmentShelfView(thumbnails: thumbnails)
        if attachmentShelf == nil {
            attachmentShelf = view
            addSubview(view)
        }
        view.onOpen = { [weak self] tile in self?.onAction?(.openAttachment(block: found.index, tile: tile)) }
        view.show(found.shelf, at: found.shelf.frames(width: row.geometry.blockTexts[found.index].width))
        view.focus(focusedAction)
        placeAttachments()
    }

    func placeAttachments() {
        guard let row, let view = attachmentShelf, let found = Self.attachments(in: row) else { return }
        view.frame = row.geometry.blocks[found.index].offsetBy(dx: 0, dy: 0)
    }

    /// The shelf for VoiceOver: a group of "3 attached files", each a button named by its file that opens it in the
    /// preview pane, at its frame in the row.
    func attachmentsElement(
        _ shelf: AttachmentShelf,
        frame  : CGRect,
        in row : PreparedRow
    ) -> NSAccessibilityElement {
        let group = NSAccessibilityElement()
        group.setAccessibilityParent(self)
        group.setAccessibilityFrameInParentSpace(frame)
        group.setAccessibilityRole(.group)
        group.setAccessibilityLabel(shelf.tiles.count == 1 ? "1 attached file" : "\(shelf.tiles.count) attached files")

        let index = Self.attachments(in: row)?.index ?? 0
        let tiles = shelf.frames(width: row.geometry.blockTexts[index].width)
        group.setAccessibilityChildren(zip(shelf.tiles.indices, tiles).map { tile, placed in
            let button = AttachmentTileElement { [weak self] in self?.onAction?(.openAttachment(block: index, tile: tile)) }
            button.setAccessibilityParent(group)
            // ponytail: an element's parent space is the group's frame, from its bottom-left, unlike the row's flipped one.
            button.setAccessibilityFrameInParentSpace(CGRect(x: placed.minX, y: frame.height - placed.maxY,
                                                             width: placed.width, height: placed.height))
            button.setAccessibilityRole(.button)
            button.setAccessibilityLabel(shelf.tiles[tile].name)
            button.setAccessibilityHelp("Opens a preview.")
            return button
        })
        return group
    }
}

/// AttachmentTileElement is one file of a message's shelf for VoiceOver: a button that opens it in the preview pane.
/// Accessibility presses it from its own entry point, which hands the opening to the main actor.
nonisolated final class AttachmentTileElement: NSAccessibilityElement {

    private let open: @MainActor @Sendable () -> Void

    @MainActor
    init(open: @escaping @MainActor @Sendable () -> Void) {
        self.open = open
        super.init()
    }

    override func accessibilityPerformPress() -> Bool {
        let open = open
        if Thread.isMainThread {
            MainActor.assumeIsolated { open() }
        } else {
            Task { @MainActor in open() }
        }
        return true
    }
}
#endif
