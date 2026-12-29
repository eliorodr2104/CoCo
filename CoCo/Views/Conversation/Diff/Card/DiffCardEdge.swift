#if os(macOS)
import SwiftUI

/// What a light has run along so far of the diff's glass, both ways from its top right corner, as a part of the very
/// path the glass is drawn in: one of its own would leave it at the corners.
nonisolated struct DiffCardEdge: Shape {

    var outline: QuoteOutline
    /// How much of it, from 0 to 1.
    var run    : CGFloat

    var animatableData: AnimatablePair<QuoteOutline, CGFloat> {
        get { AnimatablePair(outline, run) }
        set { (outline, run) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let whole = QuoteCardShape(outline: outline).path(in: rect)
        guard run < 1 else { return whole }
        guard run > 0 else { return Path() }

        // A rounded rectangle begins halfway down its right side and goes down from there, so that corner is near its end.
        let size   = outline.bounds.size
        let corner = 1 - size.height / max(4 * (size.width + size.height), 1)
        var path   = whole.trimmedPath(from: corner - run / 2, to: min(corner + run / 2, 1))
        guard corner + run / 2 > 1 else { return path }

        // On from where that ends, as one line: two would show where their ends meet.
        whole.trimmedPath(from: 0, to: corner + run / 2 - 1).forEach { element in
            switch element {
            case .move, .closeSubpath              : break
            case .line(let end)                    : path.addLine(to: end)
            case .quadCurve(let end, let bend)     : path.addQuadCurve(to: end, control: bend)
            case .curve(let end, let out, let into): path.addCurve(to: end, control1: out, control2: into)
            }
        }
        return path
    }
}
#endif
