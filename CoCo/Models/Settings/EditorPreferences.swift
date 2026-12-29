import SwiftUI

/// How the editor shows a file and what its keys write, apart from the font's family, size and line spacing.
nonisolated struct EditorPreferences: Sendable, Hashable, Codable {

    static let tabWidths = [2, 4, 8]

    /// Whether `->` and `!=` are one sign, in fonts that have it. In the chat's code too.
    var usesLigatures     = true
    /// How many columns a tab goes, and how many spaces a step is. One of `tabWidths`.
    var tabWidth          = 4
    /// Only for a file that is not indented yet: any other goes on as it is.
    var indentsWithSpaces = true
    var wrapsLines        = true
    var showsLineNumbers  = true
    /// Spaces and tabs.
    var showsInvisibles   = false

    init() {}

    /// Missing keys keep their defaults, and so does a width nobody can choose: columns are divided by it.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        usesLigatures     = try values.decodeIfPresent(Bool.self, forKey: .usesLigatures) ?? usesLigatures
        indentsWithSpaces = try values.decodeIfPresent(Bool.self, forKey: .indentsWithSpaces) ?? indentsWithSpaces
        wrapsLines        = try values.decodeIfPresent(Bool.self, forKey: .wrapsLines) ?? wrapsLines
        showsLineNumbers  = try values.decodeIfPresent(Bool.self, forKey: .showsLineNumbers) ?? showsLineNumbers
        showsInvisibles   = try values.decodeIfPresent(Bool.self, forKey: .showsInvisibles) ?? showsInvisibles
        if let width = try values.decodeIfPresent(Int.self, forKey: .tabWidth), Self.tabWidths.contains(width) { tabWidth = width }
    }

    /// One step of indentation where the text itself has none.
    var step: String { indentsWithSpaces ? String(repeating: " ", count: tabWidth) : "\t" }
}

extension EnvironmentValues {

    @Entry var editorPreferences = EditorPreferences()
}
