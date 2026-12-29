#if os(macOS)
import SwiftUI

/// What marks the chosen command: one shape for the whole list, that slides under its rows. All rows are as tall, so
/// its place is known without asking any of them, for those that were never made too.
struct ComposerCommandHighlight: View {

    static let keyWidth: CGFloat = 20

    let menu    : ComposerCommandMenu
    let shape   : RoundedRectangle
    /// Whether all of a row is on screen.
    let isInView: (Int) -> Bool
    /// Brings a row into view.
    let show    : (Int) -> Void

    /// Where it is drawn. It follows the menu, sliding or not.
    @State
    private var row = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// Told apart by both: another word can leave the same command chosen in another place, or another one in its place.
    private struct Choice: Equatable {

        let index  : Int
        let command: AgentCommand
    }

    private var choice: Choice? {
        guard menu.matches.indices.contains(menu.highlighted) else { return nil }

        return Choice(index: menu.highlighted, command: menu.matches[menu.highlighted])
    }

    var body: some View {
        shape
            .fill(Color.primary.opacity(SidebarInk.selectedFill))
            .strokeBorder(Color.primary.opacity(0.07))
            .overlay(alignment: .trailing) {
                Text("↵")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                    .frame(width: Self.keyWidth, height: 18)
                    .background(Color.primary.opacity(0.08), in: CoCoRadii.shape(5))
                    .padding(.trailing, 9)
            }
            .frame(height: ComposerCommandRow.height)
            .offset(y: CGFloat(row) * ComposerCommandRow.height)
            .accessibilityHidden(true)
            .onAppear {
                // The menu outlives its view: back in a chat, an arrow may have moved it before.
                guard menu.highlighted != row else { return }

                row = menu.highlighted
                show(row)
            }
            .onChange(of: choice) { old, new in
                guard let new else { return }

                let isSameList = old.map { menu.matches.indices.contains($0.index) && menu.matches[$0.index] == $0.command } ?? false
                // What the pointer is on is in view already: scrolling to it would slide the list from under it.
                let stays      = menu.isPointed || isInView(new.index)
                // At the edge the rows step by under it, as in the system's lists: a scroll that is animated falls
                // behind the keys when they are held.
                withAnimation(stays && isSameList && !reducesMotion ? .spring(duration: 0.2, bounce: 0.12) : nil) {
                    row = new.index
                }
                if !stays { show(new.index) }
                if !menu.isPointed {
                    // The keyboard is in the field, so nothing else says where the arrows are.
                    AccessibilityNotification.Announcement("\(new.command.name), \(new.command.kind.title)").post()
                }
            }
    }
}
#endif
