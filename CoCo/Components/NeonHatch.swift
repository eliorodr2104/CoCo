import SwiftUI

/// Slanted lines all over a frame, to be clipped to what they are in.
nonisolated struct NeonHatch: Shape {

    var gap: CGFloat = 5

    func path(in rect: CGRect) -> Path {
        Path { path in
            var x = rect.minX - rect.height
            while x < rect.maxX {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                x += gap
            }
        }
    }
}
