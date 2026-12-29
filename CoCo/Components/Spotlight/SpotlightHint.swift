/// A few words at the end of a `SpotlightPalette`'s bar, on what can be typed in it.
nonisolated struct SpotlightHint: Sendable, Hashable {

    let words    : String
    /// What is typed is not that.
    var isWarning = false
}
