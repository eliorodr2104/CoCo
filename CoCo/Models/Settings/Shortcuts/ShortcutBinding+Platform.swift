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

        self.init(key: typed, modifiers: Modifiers(event.modifierFlags))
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

extension ShortcutBinding.Modifiers {

    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option)  { insert(.option) }
        if flags.contains(.shift)   { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }
}

extension EnvironmentValues {

    @Entry var stopShortcut: KeyboardShortcut = ShortcutAction.stopTurn.defaultBinding.keyboardShortcut
    /// The shortcuts the person chose, for the editor, which reads keys itself.
    @Entry var editorShortcuts: [ShortcutAction: ShortcutBinding] = ShortcutBindingsStore.defaults
}
#endif
