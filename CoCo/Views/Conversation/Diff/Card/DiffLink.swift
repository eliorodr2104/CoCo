#if os(macOS)
import SwiftUI

/// Words that open the changes over the composer, which grow out of them and go back into them.
struct DiffLink<Label: View>: View {

    let action: (_ words: @escaping () -> QuoteOrigin?) -> Void

    @ViewBuilder
    let label: Label

    @State
    private var anchor = NSView()

    var body: some View {
        Button {
            action { [anchor] in QuoteOrigin(words: anchor) }
        } label: {
            label
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background {
            WindowAnchor(view: anchor)
                .allowsHitTesting(false)
        }
        .pointerStyle(.link)
    }
}
#endif
