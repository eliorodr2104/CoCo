import CoreGraphics

/// How far each strip over the composer's box is out of it, as it is drawn.
nonisolated struct ComposerRise: Equatable {

    var outgoing: CGFloat = 0
    var failures: CGFloat = 0
    var quotes  : CGFloat = 0

    var total: CGFloat { outgoing + failures + quotes }
}
