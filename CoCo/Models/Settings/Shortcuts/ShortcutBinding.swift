import Foundation

/// A key plus modifiers. `key` is a single lowercase character, or a name such as `return`.
nonisolated struct ShortcutBinding: Sendable, Hashable, Codable {

    struct Modifiers: OptionSet, Sendable, Hashable, Codable {

        let rawValue: Int

        static let control = Modifiers(rawValue: 1 << 0)
        static let option  = Modifiers(rawValue: 1 << 1)
        static let shift   = Modifiers(rawValue: 1 << 2)
        static let command = Modifiers(rawValue: 1 << 3)
    }

    static let namedKeySymbols: [String: String] = [
        "return": "↩",
        "tab"   : "⇥",
        "space" : "Space",
        "left"  : "←",
        "right" : "→",
        "up"    : "↑",
        "down"  : "↓",
    ]

    /// Combinations owned by macOS, text editing, the File menu, or the composer's send, queue, and steer keys.
    /// Only an action that has one as its default may be given it.
    static let reserved: Set<ShortcutBinding> = Set(
        ["q", "w", "s", ",", "h", "c", "v", "x", "a", "z", "return"].map {
            ShortcutBinding(key: $0, modifiers: .command)
        } + ["w", "z", "return"].map {
            ShortcutBinding(key: $0, modifiers: [.command, .shift])
        }
    )

    var key      : String
    var modifiers: Modifiers

    var displayText: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option)  { text += "⌥" }
        if modifiers.contains(.shift)   { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + (Self.namedKeySymbols[key] ?? key.uppercased())
    }

    var isValidKey: Bool {
        if Self.namedKeySymbols[key] != nil { return true }
        guard key.count == 1, let character = key.first else { return false }
        return character.isLetter || character.isNumber || character.isPunctuation || character.isSymbol
    }
}
