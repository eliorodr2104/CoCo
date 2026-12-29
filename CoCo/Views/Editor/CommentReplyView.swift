#if os(macOS)
import AppKit
import SwiftUI

/// What an agent says of some lines, set as it is in the chat. A long one scrolls, and is at its end while it grows.
struct CommentReplyView: View {

    static let maxHeight: CGFloat = 240

    /// Its lines are wrapped anew only each time an edge was pulled this far.
    private static let step: CGFloat = 16

    private static let id = TranscriptItem.ID.event(UUID())

    /// Changing any of these is another row.
    private struct Content: Hashable {

        let text     : String
        let width    : CGFloat
        let style    : TranscriptStyle
        let isGrowing: Bool
    }

    let text     : String
    let width    : CGFloat
    let style    : TranscriptStyle
    let isGrowing: Bool
    /// Whether an edge that gives it another width is being pulled.
    let isPulled : Bool
    /// Hears of a link that is clicked.
    let onOpen   : (String) -> Void

    @State
    private var row: PreparedRow?

    /// What its words take, and no less than they did before as long as it grows. A link takes more with its address until
    /// that is whole: all under it would go up then, and down again with the next words.
    @State
    private var height: CGFloat = 0

    /// How many times it was set, and which of those is shown.
    @State
    private var times = (begun: 0, shown: 0)

    @State
    private var cache = LayoutMeasurementCache()

    @State
    private var pipeline = MarkdownContent()

    /// What its lines are wrapped for, never more than there is.
    static func wrap(
        _ width : CGFloat,
        isPulled: Bool
    ) -> CGFloat {
        isPulled ? max((width / step).rounded(.down) * step, min(width, step)) : width
    }

    var body: some View {
        // Not a group: that has no task as long as there is nothing in it.
        ZStack(alignment: .topLeading) {
            if let row {
                let words = Row(row: row, style: style, onOpen: onOpen)
                    // What reaches from side to side in it does so at each width, before it is made for that.
                    .frame(width: width + 2 * RowGeometry.columnMargin, height: row.geometry.height)
                    .frame(height: height, alignment: .top)
                    .padding(.horizontal, -RowGeometry.columnMargin)
                    .clipped()

                if height > Self.maxHeight {
                    // Its lines fade in the room there is around it, as those of a passage do on the card of a quote.
                    let room = EditorCommentCard.spacing
                    ScrollView { words.padding(.vertical, room) }
                        .frame(height: Self.maxHeight + 2 * room)
                        .contentMargins(.vertical, room, for: .scrollIndicators)
                        .mask(QuotePassageText.fade)
                        .padding(.vertical, -room)
                        .scrollBounceBehavior(.basedOnSize)
                        .defaultScrollAnchor(isGrowing ? .bottom : .top, for: .initialOffset)
                        .defaultScrollAnchor(.bottom, for: .sizeChanges)
                } else {
                    words
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .task(id: Content(text: text, width: Self.wrap(width, isPulled: isPulled), style: style, isGrowing: isGrowing)) { await prepare() }
    }

    private func prepare() async {
        times.begun += 1
        let time   = times.begun
        let result = await RowPreparation.prepare(
            [TranscriptItem(
                id            : Self.id,
                kind          : .assistantReply(text: text, isInterrupted: false),
                date          : .now,
                authorID      : nil,
                continuesGroup: true
            )],
            assistantName: "CoCo",
            width        : Self.wrap(width, isPulled: isPulled) + 2 * RowGeometry.columnMargin,
            style        : style,
            cache        : cache,
            pipeline     : pipeline
        )
        cache.merge(result.measured)
        // It has gone on by now. Were only the last of it shown, there would be nothing until the agent is done.
        guard time > times.shown, let new = result.rows.first else { return }

        let isAsWide = row?.geometry.rowWidth == new.geometry.rowWidth
        times.shown = time
        // Without what a row has under its words.
        height      = max(isGrowing && isAsWide ? height : 0, new.geometry.surface.maxY)
        row         = new
    }

    private struct Row: NSViewRepresentable {

        let row   : PreparedRow
        let style : TranscriptStyle
        let onOpen: (String) -> Void

        func makeNSView(context: Context) -> TranscriptRowView {
            TranscriptRowView()
        }

        func updateNSView(_ view: TranscriptRowView, context: Context) {
            view.onAction = { [weak view] action in
                switch action {
                case .openLink(let destination, _, _):
                    onOpen(destination)
                case .copyBlock:
                    guard let text = row.copyText(of: action) else { return }

                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    view?.showCopied(action)
                default:
                    break
                }
            }
            view.backdrop = NSColor(named: style.theme.surfaceColorName)
            view.configure(row, style: style, assistantName: "CoCo", avatar: nil, selection: nil)
        }
    }
}
#endif
