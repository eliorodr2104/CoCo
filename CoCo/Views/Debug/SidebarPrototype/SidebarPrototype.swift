#if DEBUG && os(macOS)
import AppKit
import SwiftUI

/// The two ideas for the next sidebar that can be tried live from the Debug menu, on made-up chats in a window of
/// their own. Nothing of the app is read or written.
enum SidebarPrototype: String, CaseIterable {

    /// A trunk under each project, and roots only for the chats that matter.
    case tree
    /// The same tree under a glass toolbar, whose filters open across the split view.
    case filters

    var title: String {
        switch self {
            case .tree   : "Sidebar Prototype: Glass Tree"
            case .filters: "Sidebar Prototype: Glass Toolbar & Filters"
        }
    }

    /// The windows on screen. AppKit does not keep them.
    private static var windows: [SidebarPrototype: NSWindow] = [:]

    /// Opens the window of this prototype, or brings back the one that is open.
    @discardableResult
    func open() -> NSWindow {
        if let window = Self.windows[self], window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return window
        }
        let model  = PrototypeSidebarModel()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1_060, height: 740),
            styleMask  : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing    : .buffered,
            defer      : false
        )
        window.title                      = title
        window.titleVisibility            = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed       = false
        window.contentViewController      = NSHostingController(rootView: PrototypeShell(prototype: self, model: model))
        // Low enough for the filters to be whole.
        window.contentMinSize             = NSSize(width: 720, height: 400)
        window.setContentSize(NSSize(width: 1_060, height: 740))
        window.center()
        model.onAppearance = { [weak window] name in window?.appearance = NSAppearance(named: name) }
        model.applyAppearance()
        Self.windows[self] = window
        window.makeKeyAndOrderFront(nil)
        return window
    }
}
#endif
