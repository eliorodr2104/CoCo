import Foundation

/// A text cut into its lines, each with the break that ends it, counted as the editor counts them.
///
/// Measured in UTF-16, as the editor measures, and compared unit by unit: two spellings of the same `é` are not the
/// same line, since they are not the same file.
nonisolated struct TextLines: Sendable {

    /// A line as a key, hashed and compared by its bytes.
    struct Line: Hashable, Sendable {

        fileprivate let units: ArraySlice<UInt16>

        static func == (lhs: Line, rhs: Line) -> Bool {
            guard lhs.units.count == rhs.units.count else { return false }

            return lhs.units.withUnsafeBytes { left in
                rhs.units.withUnsafeBytes { right in
                    guard let left = left.baseAddress, let right = right.baseAddress else { return true }

                    return memcmp(left, right, lhs.units.count * MemoryLayout<UInt16>.stride) == 0
                }
            }
        }

        func hash(into hasher: inout Hasher) {
            units.withUnsafeBytes { hasher.combine(bytes: $0) }
        }
    }

    let units: [UInt16]

    /// Where each line begins, and where the last one ends.
    private let bounds: [Int]

    init(_ text: String) {
        let string = text as NSString
        let length = string.length
        let units  = [UInt16](unsafeUninitializedCapacity: length) { buffer, count in
            if let start = buffer.baseAddress { string.getCharacters(start, range: NSRange(location: 0, length: length)) }
            count = length
        }
        var bounds = [0]
        var place  = 0
        while place < length {
            let unit = units[place]
            place += 1
            switch unit {
            case 0x000D:
                if place < length, units[place] == 0x000A { place += 1 }
                bounds.append(place)
            case 0x000A, 0x0085, 0x2028, 0x2029:
                bounds.append(place)
            default:
                break
            }
        }
        if bounds[bounds.count - 1] != length { bounds.append(length) }
        self.units  = units
        self.bounds = bounds
    }

    var count: Int { bounds.count - 1 }

    /// Whether the last line has no break after it, so nothing can be put under it as it is.
    var isOpenEnded: Bool {
        guard let last = units.last else { return false }

        return ![0x000A, 0x000D, 0x0085, 0x2028, 0x2029].contains(last)
    }

    subscript(line: Int) -> Line {
        Line(units: units[bounds[line]..<bounds[line + 1]])
    }

    func offsets(of lines: Range<Int>) -> Range<Int> {
        bounds[lines.lowerBound]..<bounds[lines.upperBound]
    }

    func slice(_ lines: Range<Int>) -> ArraySlice<UInt16> {
        units[offsets(of: lines)]
    }

    func text(of lines: Range<Int>) -> String {
        String(decoding: slice(lines), as: UTF16.self)
    }

    func isSame(
        _ lines   : Range<Int>,
        as other  : TextLines,
        _ otherOnes: Range<Int>
    ) -> Bool {
        Line(units: slice(lines)) == Line(units: other.slice(otherOnes))
    }
}
