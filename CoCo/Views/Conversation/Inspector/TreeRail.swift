#if os(macOS)
import SwiftUI

/// The trunk of a tree beside one of its rows, with the ring something grows from or the branch that leaves for the
/// row. It is one path of one thickness, on whole pixels: rows under each other make a single line. `TreeLight` goes
/// over it.
struct TreeRail: View {

    /// The same column as the sidebar's, so what is in a tree lines up wherever it is.
    static let width: CGFloat = SidebarMetrics.rail
    static let gap  : CGFloat = SidebarMetrics.railGap

    enum Kind: Equatable {
        /// Where the tree begins.
        case head(hasMore: Bool)
        /// A knot others grow from, as a folder.
        case fork(hasMore: Bool)
        case leaf(isLast: Bool)
        /// Only goes by, to what comes under the row.
        case trunk
    }

    let kind  : Kind
    /// How far down the row it is level with; nil for its middle.
    var middle: CGFloat?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Lines(kind: kind, middle: middle)
                .stroke(Color.primary.opacity(0.17), lineWidth: TreePath.lineWidth)
            if let radius {
                Ring(radius: radius, middle: middle)
                    .stroke(Color.primary.opacity(0.5), lineWidth: TreePath.lineWidth)
            }
            if case .head = kind {
                Ring(radius: 1.25, middle: middle)
                    .fill(Color.primary.opacity(0.85))
            }
        }
        .frame(width: Self.width + Self.gap)
        .accessibilityHidden(true)
    }

    private var radius: CGFloat? {
        switch kind {
        case .head: TreePath.head
        case .fork: TreePath.knot
        case .leaf, .trunk: nil
        }
    }

    private struct Lines: Shape {

        let kind  : Kind
        let middle: CGFloat?

        func path(in rect: CGRect) -> Path {
            let middle = middle ?? rect.midY
            var path   = Path()
            switch kind {
            case .head(let hasMore):
                if hasMore { path.addTrunk(from: middle + TreePath.head, to: rect.maxY) }
            case .fork(let hasMore):
                path.addTrunk(from: rect.minY, to: middle - TreePath.knot)
                if hasMore { path.addTrunk(from: middle + TreePath.knot, to: rect.maxY) }
            case .leaf(let isLast):
                path.addBranch(from: rect.minY, to: middle)
                // On from where the branch leaves it, and not over it again.
                if !isLast { path.addTrunk(from: middle - TreePath.bend, to: rect.maxY) }
            case .trunk:
                path.addTrunk(from: rect.minY, to: rect.maxY)
            }
            return path
        }
    }

    private struct Ring: Shape {

        let radius: CGFloat
        let middle: CGFloat?

        func path(in rect: CGRect) -> Path {
            Path(ellipseIn: CGRect(x: TreePath.trunk - radius, y: (middle ?? rect.midY) - radius, width: 2 * radius, height: 2 * radius))
        }
    }
}
#endif
