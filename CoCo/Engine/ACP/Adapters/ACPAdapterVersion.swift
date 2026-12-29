import Foundation

/// The version of an adapter, as npm writes it (Semantic Versioning). There is none for a text that is not one, so
/// whatever holds it can be compared, and can be put in a command.
nonisolated struct ACPAdapterVersion: Sendable, Hashable, Comparable, CustomStringConvertible {

    private let core      : [Int]
    /// Empty for a release. What was built with it (`+…`) is left out, as it makes no version newer.
    private let prerelease: [String]

    var description: String {
        core.map(String.init).joined(separator: ".") + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    init?(_ text: String) {
        guard let match = text.wholeMatch(
            of: /v?((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))(?:-([0-9A-Za-z.\-]+))?(?:\+[0-9A-Za-z.\-]+)?/
        ) else { return nil }

        // A number too large for `Int` is no version.
        let core       = match.1.split(separator: ".").compactMap { Int($0) }
        let prerelease = match.2?.split(separator: ".", omittingEmptySubsequences: false).map(String.init) ?? []
        guard core.count == 3,
              prerelease.allSatisfy({ !$0.isEmpty && !(Self.isNumber($0) && $0.count > 1 && $0.hasPrefix("0")) }) else { return nil }

        self.core       = core
        self.prerelease = prerelease
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.core != rhs.core { return lhs.core.lexicographicallyPrecedes(rhs.core) }
        // A release is newer than all that led to it.
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty { return !lhs.prerelease.isEmpty && rhs.prerelease.isEmpty }

        return lhs.prerelease.lexicographicallyPrecedes(rhs.prerelease, by: precedes)
    }

    private static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        switch (isNumber(lhs), isNumber(rhs)) {
        // Without zeros before them, the longer number is the larger one, however long it is.
        case (true, true):   (lhs.count, lhs) < (rhs.count, rhs)
        case (true, false):  true
        case (false, true):  false
        case (false, false): lhs < rhs
        }
    }

    private static func isNumber(_ text: String) -> Bool {
        text.utf8.allSatisfy { (0x30...0x39).contains($0) }
    }
}
