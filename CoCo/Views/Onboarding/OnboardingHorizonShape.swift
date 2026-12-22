#if os(macOS)
import SwiftUI

/// Shallow arc whose crest touches the top of the rect and whose ends sit at `sagitta` below it.
/// Closed, it also covers everything under the arc down to the bottom of the rect.
nonisolated struct OnboardingHorizonShape: Shape {

    let sagitta : CGFloat
    var isClosed: Bool = false

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + sagitta))
            // A quadratic curve peaks halfway to its control point.
            path.addQuadCurve(
                to     : CGPoint(x: rect.maxX, y: rect.minY + sagitta),
                control: CGPoint(x: rect.midX, y: rect.minY - sagitta)
            )
            if isClosed {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}
#endif
