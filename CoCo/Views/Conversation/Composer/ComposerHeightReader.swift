#if os(macOS)
import SwiftUI

/// Lays out `content` clear of the composer. It is the only thing that is made again as the composer grows, frame
/// by frame: read any higher up, its height would take the whole window with it.
struct ComposerHeightReader<Content: View>: View {

    let composer: ComposerViewModel

    @ViewBuilder
    let content: (CGFloat) -> Content

    var body: some View {
        content(composer.height)
    }
}
#endif
