#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// The quote's name and excerpt laid out at the width they were measured
    /// at, in the label's colours.
    static func quoteStacks(
        of row    : PreparedRow,
        assistantName: String,
        style     : TranscriptStyle
    ) -> (name: TextStack?, text: TextStack?) {
        guard let quote = row.item.quote, let frame = row.geometry.quoteText else { return (nil, nil) }

        let name       = row.geometry.quoteName.map { _ in
            RowPreparation.textStack(
                RowPreparation.quoteName(
                    assistantName,
                    style: style,
                    color: .labelColor
                ),
                width       : frame.width,
                maximumLines: 1
            )
        }
        let text       = RowPreparation.textStack(
            RowPreparation.quoteExcerpt(
                quote,
                style: style,
                color: .secondaryLabelColor
            ),
            width       : frame.width,
            maximumLines: RowGeometry.quoteLines
        )
        return (name, text)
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
        case .daySeparator, .contextSeparator, .executionInterrupted, .activityNotShown:
            return (now.start + now.width / 2 - placed.start - placed.width / 2).rounded()
        default:
            return now.start - placed.start
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize.width != frame.width
        super.setFrameSize(newSize)
        guard changed else { return }
        placeCopyIcons()
        placeFooterActions()
        placePictures()
        needsDisplay = true
    }

    /// The copy icons and the chevron take no press of their own; the row decides what a press on them does.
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
