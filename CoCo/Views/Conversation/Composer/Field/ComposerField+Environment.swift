#if os(macOS)
import SwiftUI

extension ComposerField {

    /// Link exposes the underlying `ComposerScrollView` weakly once SwiftUI builds the field.
    @MainActor
    final class Link {

        weak var view: ComposerScrollView?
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
