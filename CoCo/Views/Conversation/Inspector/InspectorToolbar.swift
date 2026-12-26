#if os(macOS)
import SwiftUI

/// The part of the window's toolbar over `Details`: their tabs, what opens another, and the button that puts them away.
/// The button is there without them too, at the same place.
///
/// It is one item for as long as the window is there. Items that come and go are laid out at once, which had the chat's
/// buttons in the middle of the chat before the column was there, and a button given another item can not morph.
struct InspectorToolbar: ToolbarContent {

    let strip: InspectorTabStrip
    let add  : InspectorAddMenu

    /// Of the column, all of it.
    @Binding
    var width: CGFloat

    /// How much of it is in the window.
    let shownWidth: () -> CGFloat

    @Binding
    var isPresented: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            InspectorToolbarRow(strip: strip, add: add, width: $width, shownWidth: shownWidth, isPresented: $isPresented)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
#endif
