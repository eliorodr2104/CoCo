/// How it went to bring the editor and a file together.
nonisolated enum EditorSync: Sendable {
    /// They are the same now: the text was written, or was there already.
    case same(DiskText)
    /// Others changed the file, and nothing was written: the editor takes this first.
    case merged(LineMerge, DiskText)
}
