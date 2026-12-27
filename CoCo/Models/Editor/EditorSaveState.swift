/// How what is on screen stands to the file.
nonisolated enum EditorSaveState: Sendable, Hashable {
    case saved
    /// There is something to save, and it will be as soon as it can.
    case edited
    case saving
}
