#if os(macOS)
import AppKit
import SwiftUI

extension NSColor {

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
}
#endif
