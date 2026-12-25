#if os(macOS)
import SwiftUI

/// The lanes beside one commit: the lines that come down to it from the row above, those that leave for the one
/// below, and its own mark. Each row draws its half of a line, and the halves meet where the rows do.
///
/// Equal to another when both draw the same: the pointer going from branch to branch leaves alone the rows that
/// neither runs past.
struct CommitLanes: View, Equatable {

    let graph    : GitGraph
    let index    : Int
    let lit      : (lane: Int, rows: Range<Int>)?
    let isPointed: Bool

    @Environment(\.cocoTheme)
    private var theme

    // A canvas is drawn again for another appearance only when it asks for it.
    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Canvas { context, size in
            _ = colorScheme
            let row    = graph.rows[index]
            let middle = size.height / 2
            if index > 0 {
                for edge in graph.rows[index - 1].edges { draw(edge, of: index - 1, from: middle - size.height, to: middle, in: context) }
            }
            for edge in row.edges { draw(edge, of: index, from: middle, to: middle + size.height, in: context) }
            mark(row, at: CGPoint(x: GitGraphMetrics.x(of: row.lane), y: middle), in: context)
        }
        .accessibilityHidden(true)
    }

    nonisolated static func == (lhs: CommitLanes, rhs: CommitLanes) -> Bool {
        lhs.index == rhs.index
            && lhs.isPointed == rhs.isPointed
            // Any lit branch dims the lines that are not on it.
            && (lhs.lit == nil) == (rhs.lit == nil)
            && lhs.litLane(at: lhs.index) == rhs.litLane(at: rhs.index)
            && lhs.litLane(at: lhs.index - 1) == rhs.litLane(at: rhs.index - 1)
            // The last row's lines end in dashes.
            && lhs.graph.rows.count == rhs.graph.rows.count
            && lhs.graph.rows[lhs.index] == rhs.graph.rows[rhs.index]
            && (lhs.index == 0 || lhs.graph.rows[lhs.index - 1].edges == rhs.graph.rows[rhs.index - 1].edges)
    }

    /// The lane that is lit in the lines that leave `row`.
    private nonisolated func litLane(at row: Int) -> Int? {
        lit.flatMap { $0.rows.contains(row) ? $0.lane : nil }
    }

    private func color(_ lane: Int) -> Color {
        Color(nsColor: TranscriptColors.lane(lane, theme: theme))
    }

    private func draw(_ edge: GitGraph.Edge, of row: Int, from top: CGFloat, to bottom: CGFloat, in context: GraphicsContext) {
        let isLit  = litLane(at: row) == edge.lane
        let isLast = row == graph.rows.count - 1
        let start  = CGPoint(x: GitGraphMetrics.x(of: edge.from), y: top)
        // It goes on in commits that are not shown.
        let end    = CGPoint(x: GitGraphMetrics.x(of: edge.to), y: isLast ? top + GitGraphMetrics.tail : bottom)
        var context = context
        context.opacity = isLit ? 1 : (isLast ? 0.35 : 0.55) * (lit == nil ? 1 : 0.5)
        context.stroke(
            Path(GitGraphMetrics.line(from: start, to: end)),
            // From the one branch's colour to the other's, along the whole of it.
            with : .linearGradient(
                Gradient(colors: TranscriptColors.lanes(from: edge.from, to: edge.to, theme: theme)),
                startPoint: start,
                endPoint  : end
            ),
            style: StrokeStyle(lineWidth: isLit ? 1.5 : 1, dash: isLast ? [2, 3] : [])
        )
    }

    /// A small dot; a ring for a commit no remote has; and a ring around the one this checkout stands on.
    private func mark(_ row: GitGraph.Row, at center: CGPoint, in context: GraphicsContext) {
        func circle(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        let ink    = color(row.lane)
        let isHead = row.commit.isHead
        // No line touches it.
        var hole = context
        hole.blendMode = .clear
        hole.fill(circle(isHead ? 6.5 : 4.5), with: .color(.black))

        if isPointed {
            var glow = context
            glow.addFilter(.blur(radius: 4))
            glow.fill(circle(5), with: .color(ink.opacity(0.8)))
        }
        if isHead { context.stroke(circle(5), with: .color(ink), lineWidth: 1) }
        if row.commit.isUnpushed {
            context.stroke(circle(isHead ? 2.25 : 2.75), with: .color(ink), lineWidth: 1.25)
        } else {
            context.fill(circle(2.5), with: .color(ink))
        }
    }
}
#endif
