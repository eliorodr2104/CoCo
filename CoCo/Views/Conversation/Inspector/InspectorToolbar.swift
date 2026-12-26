#if os(macOS)
import SwiftUI

/// The part of the window's toolbar over `Details`: their tabs, what opens another, and the button that puts them away.
/// The button is there without them too, at the same place. A toolbar keeps what a closed column brought to it, so the
/// rest is taken out by hand. It follows the column in a body of its own.
struct InspectorToolbar: ToolbarContent {

    /// What is right of the tabs, to the window's edge.
    private static let trailing: CGFloat = 89
    /// How far before the column the room of the tabs begins, for the chat's own buttons to end before it too.
    private static let lead    : CGFloat = 4

    let strip: InspectorTabStrip
    let add  : InspectorAddMenu

    /// Of the column.
    @Binding
    var width: CGFloat

    @Binding
    var isPresented: Bool

    var body: some ToolbarContent {
        if isPresented {
            // There without a tab too, or the chat's buttons would be over the column.
            ToolbarItem(placement: .primaryAction) {
                strip
                    .padding(.leading, 2 * Self.lead)
                    .frame(width: max(width, ChatInspector.minimumWidth) - Self.trailing + Self.lead)
            }
            .sharedBackgroundVisibility(.hidden)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            if isPresented { add }

            DetailsButton(isPresented: $isPresented)
        }
    }
}
#endif
