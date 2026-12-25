#if os(macOS)
import Foundation

/// What the height of a failed run's suggested commands depends on.
nonisolated struct ErrorSuggestionSizeKey: Sendable, Hashable {

    let suggestions: [TerminalCommandSuggestion]
    let style      : TranscriptStyle
    let width      : Int
}
#endif
