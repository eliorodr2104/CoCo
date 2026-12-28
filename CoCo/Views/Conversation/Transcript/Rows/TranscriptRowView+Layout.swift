#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// Each quote's excerpt and note laid out at the width they were measured at.
    static func quoteStacks(
        of row: PreparedRow,
        style : TranscriptStyle
    ) -> [(text: TextStack, note: TextStack?)] {
        // As wide as it was measured.
        let width    = row.geometry.quotes.first?.text.width ?? 0
        let excerpts = RowPreparation.quoteExcerpts(row.item.quotes, width: width, style: style)

        return zip(zip(row.item.quotes, excerpts), row.geometry.quotes).map { quoted, place in
            (
                text: RowPreparation.textStack(
                    quoted.1.text,
                    width       : place.text.width,
                    maximumLines: quoted.1.lines
                ),
                note: quoted.0.note.map { note in
                    RowPreparation.textStack(
                        RowPreparation.quoteNote(note, style: style),
                        width: place.text.width
                    )
                }
            )
        }
    }

    static func isPersonMessage(_ row: PreparedRow) -> Bool {
        if case .personMessage = row.item.kind { true } else { false }
    }

    /// How far a row's parts move from where they were placed: a live resize
    /// widens the row before its parts are placed again off the main thread.
    /// The column is centred, so a row's parts follow its start, the person's
    /// bubble its end and a divider its centre, on whole points.
    func drift(of row: PreparedRow) -> CGFloat {
        let placed = RowGeometry.column(rowWidth: row.geometry.rowWidth)
        let now    = RowGeometry.column(rowWidth: bounds.width)
        switch row.item.kind {
        case .personMessage:
            return (now.start + now.width - placed.start - placed.width).rounded()
        case .daySeparator, .contextSeparator, .providerChanged, .notice, .activityNotShown:
            return (now.start + now.width / 2 - placed.start - placed.width / 2).rounded()
        default:
            return now.start - placed.start
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize.width != frame.width
        super.setFrameSize(newSize)
        guard changed else { return }
        row         = made?.placed(in: newSize.width)
        placedLinks = nil
        litCommit = nil
        endHandoff()
        endModelChange()
        placeTexts()
        placeCopyIcons()
        placeChangesLink()
        placeFailureActions()
        placePictures()
        placeCards()
        needsDisplay = true
    }

    /// The copy icons take no press of their own; the row decides what a press on them does.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSImageView ? self : hit
    }

    /// Replaces the drawn selection and nothing else.
    func show(selection range: NSRange?) {
        guard range != selection else { return }
        selection    = range
        needsDisplay = true
    }
}
#endif
