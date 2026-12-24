#if DEBUG && os(macOS)
import SwiftUI

/// The sign at the end of a branch, drawn with the branch's own line. Each state has a shape of its own, so none is
/// told by its colour alone.
struct PrototypeNode: View {

    /// Of the ring, to the middle of its line.
    nonisolated static let radius : CGFloat = 3.5
    /// Of the lozenge, to its corners.
    nonisolated static let lozenge: CGFloat = 4.5

    let reach: PrototypeReach
    let color: Color

    var body: some View {
        ZStack {
            switch reach {
                case .none, .selected:
                    EmptyView()
                case .working:
                    ring
                case .unread:
                    ring.opacity(0.5)
                    Circle()
                        .fill(color)
                        .frame(width: 3, height: 3)
                case .waiting:
                    Self.diamond(Self.lozenge).stroke(color, style: PrototypeBranch.pen)
                case .failed:
                    Self.cross(2.75).stroke(color, style: PrototypeBranch.pen)
            }
        }
        .frame(width: 12, height: 12)
    }

    private var ring: some View {
        Circle()
            .stroke(color, lineWidth: PrototypeBranch.lineWidth)
            .frame(width: Self.radius * 2, height: Self.radius * 2)
    }

    private static func diamond(_ half: CGFloat) -> Path {
        Path { path in
            path.addLines([
                CGPoint(x: 6 - half, y: 6), CGPoint(x: 6, y: 6 - half),
                CGPoint(x: 6 + half, y: 6), CGPoint(x: 6, y: 6 + half),
            ])
            path.closeSubpath()
        }
    }

    private static func cross(_ half: CGFloat) -> Path {
        Path { path in
            path.addLines([CGPoint(x: 6 - half, y: 6 - half), CGPoint(x: 6 + half, y: 6 + half)])
            path.addLines([CGPoint(x: 6 + half, y: 6 - half), CGPoint(x: 6 - half, y: 6 + half)])
        }
    }
}
#endif
