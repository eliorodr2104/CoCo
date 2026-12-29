#if os(macOS)
import SwiftUI

/// The part of the window's toolbar over `Details`, in a body of its own: their tabs come and go without the window's.
struct DetailsToolbar: ToolbarContent {

    let column: DetailsColumn

    var body: some ToolbarContent { column.inspector.toolbar }
}
#endif
