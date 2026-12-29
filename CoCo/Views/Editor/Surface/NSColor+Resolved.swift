#if os(macOS)
import AppKit
import SwiftUI

nonisolated extension NSColor {

    /// The same colour in plain sRGB. In the one that comes from `Color` words take three times as long to draw: its color
    /// space is looked into for every word.
    convenience init(_ color: Color.Resolved) {
        self.init(
            srgbRed: CGFloat(color.red),
            green  : CGFloat(color.green),
            blue   : CGFloat(color.blue),
            alpha  : CGFloat(color.opacity)
        )
    }

    /// What it is in the appearance that is being drawn in, on any thread. Nil for one that is no colour, as a pattern.
    var resolved: Color.Resolved? {
        usingColorSpace(.sRGB).map { color in
            Color.Resolved(
                red    : Float(color.redComponent),
                green  : Float(color.greenComponent),
                blue   : Float(color.blueComponent),
                opacity: Float(color.alphaComponent)
            )
        }
    }
}
#endif
