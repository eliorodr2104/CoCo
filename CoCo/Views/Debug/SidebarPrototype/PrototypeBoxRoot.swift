#if DEBUG && os(macOS)
import CoreGraphics

/// The lines of the filters' boxes: the outline that light runs along, and the root under a row that joins the
/// boxes that are on.
nonisolated enum PrototypeBoxRoot {

    /// Of the root under the boxes, to the middle of its line. A quarter off, for edges on whole pixels.
    static let drop : CGFloat = 8.25
    private static let bend : CGFloat = 7

    /// A closed outline from the middle of the top, so that the middle of the bottom is half of the way: light that
    /// comes in there goes up both sides at once. Its parts are the same at any radius, so one turns into another.
    static func outline(
        _ rect: CGRect,
        radius: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        for (corner, next) in [
            (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
            (CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)),
            (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY)),
            (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY)),
        ] {
            path.addArc(tangent1End: corner, tangent2End: next, radius: min(radius, rect.width / 2, rect.height / 2))
        }
        path.closeSubpath()
        return path
    }

    /// Out of the first of `boxes`, along under the row and up into the last, in one line, with a bend into each
    /// between them. Nothing for one box alone.
    static func path(joining boxes: [CGRect]) -> CGPath? {
        let boxes = boxes.sorted { $0.minX < $1.minX }
        guard boxes.count > 1, let first = boxes.first, let last = boxes.last else { return nil }

        let foot = first.maxY - 0.75
        let rail = first.maxY + drop
        let path = CGMutablePath()
        path.move(to: CGPoint(x: stem(first), y: foot))
        path.addArc(tangent1End: CGPoint(x: stem(first), y: rail), tangent2End: CGPoint(x: stem(last), y: rail), radius: bend)
        path.addArc(tangent1End: CGPoint(x: stem(last), y: rail), tangent2End: CGPoint(x: stem(last), y: foot), radius: bend)
        path.addLine(to: CGPoint(x: stem(last), y: foot))
        for box in boxes.dropFirst().dropLast() {
            path.move(to: CGPoint(x: stem(box) - bend, y: rail))
            path.addArc(tangent1End: CGPoint(x: stem(box), y: rail), tangent2End: CGPoint(x: stem(box), y: foot), radius: bend)
            path.addLine(to: CGPoint(x: stem(box), y: foot))
        }
        return path
    }

    static func stem(_ box: CGRect) -> CGFloat {
        box.midX.rounded(.down) + 0.25
    }
}
#endif
