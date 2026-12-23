import SwiftUI

/// A quote's outline as a shape that animates from one to another. It is where the outline says, over the
/// top-left of what it is the shape of.
nonisolated struct QuoteCardShape: Shape {

    var outline: QuoteOutline

    var animatableData: QuoteOutline {
        get { outline }
        set { outline = newValue }
    }

    func path(in rect: CGRect) -> Path {
        outline.path.offsetBy(dx: rect.minX, dy: rect.minY)
    }
}
