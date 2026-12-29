import SwiftUI

/// The outline of a quote's glass, from the staircase of a selection to a rounded card: three bands under
/// each other, which in a card are all as wide.
///
/// Going from one outline to another is going straight from each edge to the same edge, so every frame
/// follows from the two ends alone.
nonisolated struct QuoteOutline: VectorArithmetic, Sendable {

    static let selectionRadius: CGFloat = 3

    /// The bands' left edges, their right ones, the four levels that part them, then the corners' radius.
    private var values: SIMD16<Double>

    private init(values: SIMD16<Double>) {
        self.values = values
    }

    private init(
        bands : [CGRect],
        levels: [CGFloat],
        radius: CGFloat
    ) {
        values = .zero
        for index in 0 ..< 3 {
            values[index]     = bands[index].minX
            values[index + 3] = bands[index].maxX
        }
        for index in 0 ..< 4 {
            values[index + 6] = levels[index]
        }
        values[10] = radius
    }

    init(_ rect: CGRect, radius: CGFloat) {
        self.init(
            bands : [rect, rect, rect],
            levels: [0, 1, 2, 3].map { rect.minY + rect.height * $0 / 3 },
            radius: radius
        )
    }

    /// Inside the lines of a selection, so its picture hides the glass until it moves: the first line, the
    /// last, and what all of those between them cover. Lines apart from the others, such as another
    /// paragraph's, are left to the picture.
    init(selection lines: [CGRect]) {
        let runs = Self.runs(of: lines)
        let area = { (run: [CGRect]) in run.reduce(0) { $0 + $1.width * $1.height } }
        guard let run = runs.max(by: { area($0) < area($1) }), let first = run.first, let last = run.last else {
            self = .zero
            return
        }

        let middle = run.count > 2
            ? run.dropFirst().dropLast().reduce(CGRect(x: -1e6, y: first.maxY, width: 2e6, height: last.minY - first.maxY)) {
                let left = max($0.minX, $1.minX)
                return CGRect(x: left, y: $0.minY, width: max(min($0.maxX, $1.maxX) - left, 0), height: $0.height)
            }
            : CGRect(x: last.minX, y: last.minY, width: last.width, height: last.height / 2)
        guard run.count > 1, middle.width > 1 else {
            let widest = run.max { $0.width < $1.width } ?? first
            self.init(widest, radius: Self.selectionRadius)
            return
        }

        self.init(
            bands : [first, middle, last],
            levels: [first.minY, middle.minY, middle.maxY, last.maxY],
            radius: Self.selectionRadius
        )
    }

    /// The lines that follow each other without a gap, together.
    private static func runs(of lines: [CGRect]) -> [[CGRect]] {
        var runs: [[CGRect]] = []
        for line in lines.sorted(by: { ($0.minY, $0.minX) < ($1.minY, $1.minX) }) {
            if let last = runs.last?.last, abs(line.minY - last.maxY) <= 1 {
                runs[runs.count - 1].append(line)
            } else {
                runs.append([line])
            }
        }
        return runs
    }

    var bounds: CGRect {
        let left  = min(values[0], values[1], values[2])
        let right = max(values[3], values[4], values[5])
        return CGRect(x: left, y: values[6], width: right - left, height: values[9] - values[6])
    }

    func offset(by delta: CGPoint) -> QuoteOutline {
        var copy = self
        for index in 0 ..< 6 {
            copy.values[index] += delta.x
        }
        for index in 6 ..< 10 {
            copy.values[index] += delta.y
        }
        return copy
    }

    // MARK: - Path

    /// As a card or a row it is a rounded rectangle, which glass draws for far less than an outline of our own.
    var path: Path {
        let isStraight = values[0] == values[1] && values[1] == values[2] && values[3] == values[4] && values[4] == values[5]
        guard isStraight, bounds.width > 0, bounds.height > 0 else { return traced }

        return Path(roundedRect: bounds, cornerRadius: max(values[10], 0), style: .continuous)
    }

    /// From its top right corner, where the light that runs around it begins.
    var traced: Path {
        guard bounds.width > 0, bounds.height > 0 else { return Path() }

        let left   = [values[0], values[1], values[2]]
        let right  = [values[3], values[4], values[5]]
        let levels = [values[6], values[7], values[8], values[9]]
        var points: [CGPoint] = []
        for band in 0 ..< 3 {
            points += [CGPoint(x: right[band], y: levels[band]), CGPoint(x: right[band], y: levels[band + 1])]
        }
        for band in (0 ..< 3).reversed() {
            points += [CGPoint(x: left[band], y: levels[band + 1]), CGPoint(x: left[band], y: levels[band])]
        }
        return Self.rounded(Self.corners(of: points), radius: max(values[10], 0))
    }

    /// `points` without those on a straight line, where two bands are as wide.
    private static func corners(of points: [CGPoint]) -> [CGPoint] {
        var corners = points
        var index   = 0
        while corners.count > 3, index < corners.count {
            let before = corners[(index + corners.count - 1) % corners.count]
            let after  = corners[(index + 1) % corners.count]
            let point  = corners[index]
            let turn   = (point.x - before.x) * (after.y - point.y) - (point.y - before.y) * (after.x - point.x)
            if abs(turn) < 0.01 {
                corners.remove(at: index)
                index = max(index - 1, 0)
            } else {
                index += 1
            }
        }
        return corners
    }

    /// Corners as soft as the app's other cards, and no longer than half of the shorter side beside them, so
    /// a step fades into the wall as it goes.
    private static func rounded(_ corners: [CGPoint], radius: CGFloat) -> Path {
        var path = Path()
        guard corners.count > 2 else { return path }

        for index in corners.indices {
            let corner = corners[index]
            let before = corners[(index + corners.count - 1) % corners.count]
            let after  = corners[(index + 1) % corners.count]
            let sides  = [before, after].map { hypot($0.x - corner.x, $0.y - corner.y) }
            let reach  = min(radius * 1.25, sides[0] / 2, sides[1] / 2)

            func along(_ end: CGPoint, _ length: CGFloat, _ side: CGFloat) -> CGPoint {
                CGPoint(
                    x: corner.x + (end.x - corner.x) * length / max(side, 0.001),
                    y: corner.y + (end.y - corner.y) * length / max(side, 0.001)
                )
            }
            let from = along(before, reach, sides[0])
            index == 0 ? path.move(to: from) : path.addLine(to: from)
            path.addCurve(
                to      : along(after, reach, sides[1]),
                control1: along(before, reach * 0.36, sides[0]),
                control2: along(after, reach * 0.36, sides[1])
            )
        }
        path.closeSubpath()
        return path
    }

    // MARK: - Arithmetic

    static let zero = QuoteOutline(values: .zero)

    static func + (left: QuoteOutline, right: QuoteOutline) -> QuoteOutline {
        QuoteOutline(values: left.values + right.values)
    }

    static func - (left: QuoteOutline, right: QuoteOutline) -> QuoteOutline {
        QuoteOutline(values: left.values - right.values)
    }

    mutating func scale(by factor: Double) {
        values *= factor
    }

    var magnitudeSquared: Double {
        (values * values).sum()
    }
}
