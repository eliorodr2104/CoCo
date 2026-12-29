#if os(macOS)
import SwiftUI

/// The commands of the agent over the composer's glass. It never takes the keyboard from the field.
struct ComposerCommandPopover: View {

    private static let width: CGFloat = 400
    private static let inset: CGFloat = 6
    private static let rowShape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: ComposerBox.cornerRadius, padding: inset)
    )

    let menu     : ComposerCommandMenu
    let maxWidth : CGFloat
    let maxHeight: CGFloat
    let choose   : (AgentCommand) -> Void

    /// Where the pointer was last, on the screen. The list opening or scrolling under a still pointer is no choice.
    @State
    private var pointer = NSEvent.mouseLocation

    /// What is on screen of the list. A reference, so that a scroll that writes it updates no view.
    private final class Viewport {

        var rect = CGRect.zero
    }

    @State
    private var viewport = Viewport()

    /// Reads which commands there are and not which is chosen, or each arrow would go through all of them again.
    var body: some View {
        let matches = menu.matches

        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    // By place and not by command: at each letter the rows on screen change their words, and are not
                    // made again.
                    ForEach(matches.indices, id: \.self) { index in
                        ComposerCommandRow(command: matches[index], index: index, menu: menu, choose: choose)
                    }
                }
                .background(alignment: .top) {
                    ComposerCommandHighlight(menu: menu, shape: Self.rowShape, isInView: isInView) { proxy.scrollTo($0) }
                }
                .onContinuousHover { phase in
                    let place = NSEvent.mouseLocation
                    guard case .active(let point) = phase, place != pointer else { return }

                    pointer = place
                    menu.point(at: Int(point.y / ComposerCommandRow.height))
                }
            }
            .contentMargins(Self.inset, for: .scrollContent)
            .onScrollGeometryChange(for: CGRect.self, of: \.visibleRect) { _, rect in
                viewport.rect = rect
            }
        }
        // Told, not measured: measuring would lay out every row.
        .frame(
            width : min(Self.width, max(maxWidth, 160)),
            height: min(
                CGFloat(min(matches.count, 7)) * ComposerCommandRow.height + 2 * Self.inset,
                max(maxHeight, ComposerCommandRow.height)
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Commands")
    }

    private func isInView(_ row: Int) -> Bool {
        let top = CGFloat(row) * ComposerCommandRow.height
        // Half a point for what the layout rounds.
        return top >= viewport.rect.minY - 0.5 && top + ComposerCommandRow.height <= viewport.rect.maxY + 0.5
    }
}
#endif
