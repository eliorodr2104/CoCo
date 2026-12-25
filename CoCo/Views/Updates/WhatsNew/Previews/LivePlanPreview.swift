#if os(macOS)
import SwiftUI

/// The chat's own row for a plan, whose steps get done one after the other. A click opens a step, as in the chat.
struct LivePlanPreview: View {

    /// Changing any of these is another row.
    private struct Content: Hashable {
        var done : Int
        var open : Set<Int>
        var theme: CoCoTheme
    }

    private static let steps = [
        ("Read the failing test", "The parser drops the last line when a file has no newline at its end."),
        ("Find where the line is lost", "The reader stops at the last separator and never flushes what is left."),
        ("Fix the parser", "Flush the buffer once more when the input ends."),
        ("Run the whole suite", "Every test, and the one that failed three times over."),
        ("Update the changelog", "One line, under Fixed."),
    ]
    private static let id = TranscriptItem.ID.event(UUID())

    @State
    private var done = 2

    @State
    private var open: Set<Int> = []

    @State
    private var row: PreparedRow?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let width = HighlightPreview.size.width + 2 * RowGeometry.columnMargin
        let moves = appearsActive && !reducesMotion

        ZStack(alignment: .top) {
            if let row {
                Row(row: row, theme: theme) { step in open.formSymmetricDifference([step]) }
                    .frame(width: width, height: row.geometry.height)
                    .padding(.horizontal, -RowGeometry.columnMargin)
            }
        }
        // From the top, for the steps to stay where they are when one opens.
        .padding(.top, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: Content(done: done, open: open, theme: theme)) {
            let steps = Self.steps.indices.map { index in
                PlanStep(Self.steps[index].0, index < done ? .completed : index == done ? .inProgress : .pending, detail: Self.steps[index].1)
            }
            let item = TranscriptItem(
                id            : Self.id,
                kind          : .plan(steps, open: open, isLive: true),
                date          : .now,
                authorID      : nil,
                continuesGroup: false
            )
            let result = await RowPreparation.prepare(
                [item],
                assistantName: "CoCo",
                width        : width,
                style        : TranscriptStyle(theme: theme),
                cache        : LayoutMeasurementCache(),
                pipeline     : MarkdownContent()
            )
            if !Task.isCancelled { row = result.rows.first }
        }
        .task(id: moves) {
            guard moves else { return }

            while true {
                // A plan that is done is looked at for longer.
                do { try await Task.sleep(for: .seconds(done == Self.steps.count ? 2.6 : 1.5)) } catch { return }
                done = (done + 1) % (Self.steps.count + 1)
            }
        }
    }

    private struct Row: NSViewRepresentable {

        let row    : PreparedRow
        let theme  : CoCoTheme
        let onStep : (Int) -> Void

        func makeNSView(context: Context) -> TranscriptRowView {
            TranscriptRowView()
        }

        func updateNSView(_ view: TranscriptRowView, context: Context) {
            view.onAction = { action in
                if case .togglePlanStep(let step) = action { onStep(step) }
            }
            view.configure(row, style: TranscriptStyle(theme: theme), assistantName: "CoCo", avatar: nil, selection: nil)
        }
    }
}
#endif
