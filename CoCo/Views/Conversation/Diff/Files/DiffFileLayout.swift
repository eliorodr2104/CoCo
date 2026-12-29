import CoreGraphics

/// Where every file on the diff's glass is. It follows from how many there are and the room some of them have for their
/// lines, so that nothing has to be made to know it: a lazy stack would guess, and take the reader somewhere else.
nonisolated struct DiffFileLayout: Equatable, Sendable {

    /// A file's own line.
    static let head: CGFloat = 40
    /// Under the last file.
    static let foot: CGFloat = 20

    let count: Int
    /// How high the lines under a file are, by its place among all.
    var rooms: [Int: CGFloat] = [:]

    var height: CGFloat { CGFloat(count) * Self.head + rooms.values.reduce(0, +) + Self.foot }

    func top(of index: Int) -> CGFloat {
        CGFloat(index) * Self.head + rooms.reduce(0) { $1.key < index ? $0 + $1.value : $0 }
    }

    /// The files that are between two heights, with those that are only partly.
    func files(from top: CGFloat, to bottom: CGFloat) -> Range<Int> {
        guard count > 0, bottom > top else { return 0 ..< 0 }

        let first = file(at: top)
        return first ..< max(first, file(at: bottom)) + 1
    }

    /// The nearest one, over the first and under the last.
    private func file(at y: CGFloat) -> Int {
        var y = y
        for (index, room) in rooms.sorted(by: { $0.key < $1.key }) {
            let foot = CGFloat(index + 1) * Self.head
            if y < foot { break }
            if y < foot + room { return index }
            y -= room
        }
        return min(max(Int(y / Self.head), 0), count - 1)
    }

    /// How far down to scroll for a file to be `y` under the top of a view of `height`, or as near as that goes.
    func offset(with index: Int, at y: CGFloat, in height: CGFloat) -> CGFloat {
        min(max(top(of: index) - y, 0), max(self.height - height, 0))
    }
}
