#if os(macOS)
/// A key as it is typed, and whether it is to take the place of a saved one.
nonisolated struct APIProfileKeyEntry: Sendable, Equatable {

    var text        = ""
    var isReplacing = false
}
#endif
