/// What a file has in it beside the text the editor shows. It is written back as it was.
nonisolated struct TextForm: Sendable, Hashable {

    /// It begins with the mark some editors put before UTF-8.
    var hasMark  = false
    /// Its lines end in two characters, as on Windows. In the editor they end in the one of all others.
    var hasPairs = false
}
