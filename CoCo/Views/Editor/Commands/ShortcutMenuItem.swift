#if os(macOS)
import SwiftUI

/// An action in a menu, with its picture and the shortcut the person chose.
struct ShortcutMenuItem: View {

    private let action  : ShortcutAction
    private let symbol  : String
    private let services: AppServices
    private let perform : () -> Void

    init(
        _ action: ShortcutAction,
        symbol  : String,
        services: AppServices,
        perform : @escaping () -> Void
    ) {
        self.action   = action
        self.symbol   = symbol
        self.services = services
        self.perform  = perform
    }

    var body: some View {
        Button(action: perform) {
            // macOS 27 leaves the picture of a menu item out unless it is asked for.
            Label(action.title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
        }
        .keyboardShortcut(shortcut)
    }

    /// None where the window's Search Sidebar has the same keys, which the menu must not take from it. The editor reads
    /// them itself while its text has the keyboard.
    private var shortcut: KeyboardShortcut? {
        let binding = services.shortcut(for: action)
        guard action != .findInFile || binding != services.shortcut(for: .searchSidebar) else { return nil }

        return binding.keyboardShortcut
    }
}
#endif
