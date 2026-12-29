/// A line of what a `SpotlightPalette` offers: an icon, a name, and where that is.
nonisolated struct SpotlightItem: Sendable, Hashable, Identifiable {

    let id        : String
    let title     : String
    /// Said more quietly after the title. Empty for nothing.
    var detail    = ""
    let symbolName: String
    /// Of the icon, in the asset catalog.
    let colorName : String
}
