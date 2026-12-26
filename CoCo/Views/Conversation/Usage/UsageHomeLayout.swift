import CoreGraphics

/// Which rows of the dashboard a pane has room for, and where they go. It is worked out from fixed heights, so
/// nothing is measured while the pane changes size, and it only changes when a row comes or goes.
nonisolated struct UsageHomeLayout: Equatable, Sendable {

    /// From the top. The last ones are the first to go.
    enum Row: Int, CaseIterable, Sendable {

        case greeting, numbers, heatmap, details
    }

    /// With the heatmap and the gap, as wide as the composer under it.
    static let sideWidth: CGFloat = 184
    static let columnGap: CGFloat = 40
    static let wideWidth: CGFloat = UsageHeatmap.width + columnGap + sideWidth

    private static let rowGap : CGFloat = 32
    private static let margin : CGSize  = CGSize(width: 24, height: 12)
    /// How far a row sinks as it goes.
    private static let sinking: CGFloat = 10

    /// Whether the figures stand beside the heatmap; over it otherwise.
    let isWide: Bool
    /// The lowest row there could be, and the lowest there is room for.
    let lowest: Row
    let last  : Row?

    init(fitting size: CGSize, lowest: Row) {
        let width    = size.width - 2 * Self.margin.width
        let isWide   = width >= Self.wideWidth
        let possible = width >= UsageHeatmap.width ? lowest : min(lowest, .numbers)
        let empty    = Self(isWide: isWide, lowest: lowest, last: nil)
        let last     = Row.allCases.last {
            $0 <= possible && empty.bottom(of: $0) + 2 * Self.margin.height <= size.height
        }
        self.init(isWide: isWide, lowest: lowest, last: last)
    }

    private init(isWide: Bool, lowest: Row, last: Row?) {
        self.isWide = isWide
        self.lowest = lowest
        self.last   = last
    }

    /// Whether no chart shows. The words and figures then stand in the middle; over charts they start where those do.
    var isTextOnly: Bool {
        (last ?? .greeting) <= .numbers
    }

    static func height(of row: Row) -> CGFloat {
        switch row {
            case .greeting: 51
            case .numbers:  45
            case .heatmap:  136
            case .details:  115
        }
    }

    var size: CGSize {
        CGSize(width: isWide ? Self.wideWidth : UsageHeatmap.width, height: bottom(of: lowest))
    }

    func shows(_ row: Row) -> Bool {
        guard let last, row <= last else { return false }

        // The heatmap brings its own figures when there is room beside it.
        return !(isWide && row == .numbers && last > .numbers)
    }

    /// Its place when the rows come in, one after the other.
    func order(of row: Row) -> Int {
        isWide && row > .numbers ? row.rawValue - 1 : row.rawValue
    }

    /// The top of `row` in `size`, whose middle is the pane's. What is shown is centred; a row that goes stays where it
    /// was and sinks a little, rather than follow the others to the new middle.
    func top(of row: Row) -> CGFloat {
        let place = bottom(of: row) - Self.height(of: row)
        guard let last, row <= last else { return place + rise(to: row) + Self.sinking }

        return place + rise(to: last)
    }

    /// How far down the rows go to be centred when `row` is the last of them.
    private func rise(to row: Row) -> CGFloat {
        ((bottom(of: lowest) - bottom(of: row)) / 2).rounded()
    }

    private func bottom(of row: Row) -> CGFloat {
        let rows = Row.allCases.filter { $0 <= row && !(isWide && $0 == .numbers && row > .numbers) }
        return rows.reduce(0) { $0 + Self.height(of: $1) } + CGFloat(rows.count - 1) * Self.rowGap
    }
}

nonisolated extension UsageHomeLayout.Row: Comparable {

    static func < (a: Self, b: Self) -> Bool {
        a.rawValue < b.rawValue
    }
}
