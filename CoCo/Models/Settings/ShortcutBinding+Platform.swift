#if os(macOS)
import AppKit
import SwiftUI

extension ShortcutBinding {

    private static let namedKeyCodes: [UInt16: String] = [
        36: "return", 48: "tab", 49: "space", 123: "left", 124: "right", 125: "down", 126: "up",
    ]

    /// Reads a key-down event, ignoring the effect of modifiers on the typed character.
    init?(event: NSEvent) {
        let typed = Self.namedKeyCodes[event.keyCode]
            ?? event.characters(byApplyingModifiers: [])?.lowercased()
        guard let typed else { return nil }

        var modifiers: Modifiers = []
        let flags = event.modifierFlags
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option)  { modifiers.insert(.option) }
        if flags.contains(.shift)   { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        self.init(key: typed, modifiers: modifiers)
        guard isValidKey else { return nil }
    }

    var keyboardShortcut: KeyboardShortcut {
        let equivalent: KeyEquivalent = switch key {
        case "return": .return
        case "tab":    .tab
        case "space":  .space
        case "left":   .leftArrow
        case "right":  .rightArrow
        case "up":     .upArrow
        case "down":   .downArrow
        default:       KeyEquivalent(key.first ?? " ")
        }
        var flags: SwiftUI.EventModifiers = []
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option)  { flags.insert(.option) }
        if modifiers.contains(.shift)   { flags.insert(.shift) }
        if modifiers.contains(.command) { flags.insert(.command) }
        return KeyboardShortcut(equivalent, modifiers: flags)
    }
}

extension EnvironmentValues {

    @Entry var stopShortcut: KeyboardShortcut = ShortcutAction.stopTurn.defaultBinding.keyboardShortcut
}
#endif
