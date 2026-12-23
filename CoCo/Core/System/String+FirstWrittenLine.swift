import Foundation

nonisolated extension String {

    /// The first line with something on it, trimmed; nil when there is none.
    var firstWrittenLine: String? {
        split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }
}
