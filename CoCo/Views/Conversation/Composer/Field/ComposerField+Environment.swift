#if os(macOS)
import SwiftUI

extension ComposerField {

    /// Link keeps the underlying `ComposerScrollView` once SwiftUI builds the field.
    ///
    /// The next field built with the same link takes it as it is, with its caret, its undo and a composition that is not
    /// over yet. So a composer that is shown in another place of the window is the same one there.
    @MainActor
    final class Link {

        var view: ComposerScrollView?
    }
}

extension EnvironmentValues {

    /// Text to select whole when the composer receives focus and still holds that exact value.
    @Entry
    var composerSelection: String?

    /// Ghost suggestion displayed in an empty field and accepted with Tab.
    @Entry
    var composerGhost: String?
}
#endif
