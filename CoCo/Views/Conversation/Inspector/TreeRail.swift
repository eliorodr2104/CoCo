#if os(macOS)
import SwiftUI

/// The trunk of a tree beside one of its rows, sober and always there, and the root that grows from it to the row
/// when the row matters: under the pointer, or chosen, when it is lit.
struct TreeRail: View {

    /// The same column as the sidebar's, so what is in a tree lines up wherever it is.
    static let width: CGFloat = SidebarMetrics.rail
    static let gap  : CGFloat = SidebarMetrics.railGap
    private static let trunk: CGFloat = width / 2

    enum Reach {
        case none
        case hovered
        case chosen
    }

    let reach: Reach
    /// The trunk ends here, fading out.
    var isLast = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors    : [Color.primary.opacity(0.16), Color.primary.opacity(isLast ? 0 : 0.16)],
                        startPoint: .center,
                        endPoint  : .bottom
                    )
                )
                .frame(width: 1.5)
                .padding(.leading, Self.trunk - 0.75)

            Root()
                .trim(from: 0, to: reach == .none ? 0 : 1)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .opacity(reach == .none ? 0 : 1)
                .animation(reducesMotion ? nil : .easeOut(duration: reach == .none ? 0.14 : 0.22), value: reach)
        }
        .frame(width: Self.width + Self.gap)
        .accessibilityHidden(true)
    }

    private var ink: Color {
        reach == .chosen ? Color(theme.accentColorName).legible(in: colorScheme) : Color.primary.opacity(0.34)
    }

    /// Down along the trunk and off it in one bend, to just before the row's words.
    private struct Root: Shape {

        func path(in rect: CGRect) -> Path {
            let bend: CGFloat = 9
            var path = Path()
            path.move(to: CGPoint(x: TreeRail.trunk, y: rect.minY))
            path.addLine(to: CGPoint(x: TreeRail.trunk, y: rect.midY - bend))
            path.addQuadCurve(
                to     : CGPoint(x: TreeRail.trunk + bend, y: rect.midY),
                control: CGPoint(x: TreeRail.trunk, y: rect.midY)
            )
            path.addLine(to: CGPoint(x: rect.maxX - 5, y: rect.midY))
            return path
        }
    }
}
#endif
