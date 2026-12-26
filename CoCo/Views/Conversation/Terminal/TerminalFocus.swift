#if os(macOS)
import AppKit
import SwiftUI

/// Gives the keyboard to a terminal that was just asked for, once its view is in the window. On the view of the terminal
/// itself, in both of its places: on the card and in `Details`.
struct TerminalFocus: ViewModifier {

    private static let tick : Duration = .milliseconds(16)
    /// How many ticks the view has to be there: a column that opens keeps what is in it hidden at first.
    private static let ticks = 60

    let session  : any TerminalSessionProtocol
    let terminals: TerminalWorkspaceModel?
    /// Which of the two places this is. The card is still on its way out when its terminal is asked for in `Details`.
    let isDocked : Bool

    private var isAsked: Bool {
        guard let terminals, terminals.awaitsFocus == session.id else { return false }

        return terminals.isDocked(session.id) == isDocked
    }

    func body(content: Content) -> some View {
        content.task(id: isAsked) { await focus() }
    }

    private func focus() async {
        guard isAsked else { return }

        for _ in 0 ..< Self.ticks {
            if session.isAttached {
                let view = session.attachHostView()
                if let window = view.window, !view.isHiddenOrHasHiddenAncestor {
                    window.makeFirstResponder(view)
                    break
                }
            }
            try? await Task.sleep(for: Self.tick)
            guard !Task.isCancelled else { return }
        }
        // Not any earlier, which would call this off. Nor is it kept, or the keyboard would be taken long after.
        terminals?.takeFocusRequest(for: session.id)
    }
}
#endif
