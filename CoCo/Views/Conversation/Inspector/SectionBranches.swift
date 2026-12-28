#if os(macOS)
import SwiftUI

/// The lines from a word down to each of the choices under it, as a tree lying on its side, with the light of the word
/// going on to the chosen one. They run back into the word as they close.
struct SectionBranches: View {

    let root  : CGPoint
    /// How far along each choice is.
    let tips  : [CGFloat]
    let chosen: CGFloat
    /// What is there. The light slides to another choice, and never after one that is somewhere else, as at each step of a
    /// resize: it would be off its line for as long as that goes on.
    let choice: GitComparison
    let isOpen: Bool
    let height: CGFloat

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let accent = Color(theme.accentColorName).legible(in: colorScheme, on: theme)
        let light  = Branch(start: root.x, end: chosen)
            .trim(from: 0, to: isOpen || reducesMotion ? 1 : 0)

        ZStack {
            Fork(start: root.x, ends: tips)
                .stroke(Color.primary.opacity(0.17), lineWidth: TreePath.lineWidth)
            light
                .stroke(accent.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .blur(radius: 3)
            light
                .stroke(accent, style: StrokeStyle(lineWidth: TreePath.lineWidth, lineCap: .round))
        }
        .frame(height: height)
        .offset(y: root.y)
        .opacity(isOpen ? 1 : 0)
        .animation(reducesMotion ? SectionTransition.reduced : SectionTransition.animation, value: isOpen)
        .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: choice)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Down from the word, across, and down to a choice, in arcs that touch what they join.
    private struct Branch: Shape {

        private static let bend: CGFloat = 6

        let start: CGFloat
        var end  : CGFloat

        var animatableData: CGFloat {
            get { end }
            set { end = newValue }
        }

        func path(in rect: CGRect) -> Path {
            // Where a line of one point covers whole pixels.
            let start = start.rounded(.down) + 0.5
            let end   = end.rounded(.down) + 0.5
            let bend  = min(Self.bend, abs(end - start) / 2)
            var path  = Path()
            path.move(to: CGPoint(x: start, y: rect.minY))
            if bend > 0 {
                path.addArc(tangent1End: CGPoint(x: start, y: rect.midY), tangent2End: CGPoint(x: end, y: rect.midY), radius: bend)
                path.addArc(tangent1End: CGPoint(x: end, y: rect.midY), tangent2End: CGPoint(x: end, y: rect.maxY), radius: bend)
            }
            path.addLine(to: CGPoint(x: end, y: rect.maxY))
            return path
        }
    }

    /// All of them in one stroke, which is no darker where they run together.
    private struct Fork: Shape {

        let start: CGFloat
        let ends : [CGFloat]

        func path(in rect: CGRect) -> Path {
            ends.reduce(into: Path()) { $0.addPath(Branch(start: start, end: $1).path(in: rect)) }
        }
    }
}
#endif
