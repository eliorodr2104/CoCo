#if os(macOS)
import SwiftUI

/// The changed lines of a file, all of them, with a thin light at their side that runs down them as they come.
struct DiffCodeView: View {

    let changes : GitChangesViewModel
    let document: DiffDocument
    let pieces  : PieceFlight
    let isShown : Bool

    /// How far down its lines are shown.
    @State
    private var reveal: CGFloat = 0

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let accent = Color(theme.accentColorName).legible(in: colorScheme, on: theme)

        VStack(spacing: 0) {
            DiffLinesView(
                changes : changes,
                document: document,
                reviewed: changes.reviewedHunks,
                notes   : changes.notesShown,
                pieces  : pieces
            )
            if document.leftOver > 0 {
                Text(changes.isCut ? "\(document.leftOver) more lines and others are not shown" : "\(document.leftOver) more lines are not shown")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else if changes.isCut {
                Text("The rest of this file is not shown")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
        }
        .modifier(Unrolled(reveal: reveal))
        .overlay(alignment: .topLeading) {
            LinearGradient(colors: [accent, accent.opacity(0.25), accent.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: 1.5)
                .frame(maxHeight: 260)
                .scaleEffect(y: reducesMotion ? 1 : reveal, anchor: .top)
                .opacity(reveal)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onChange(of: isShown, initial: true) {
            guard isShown else { return }

            withAnimation(reducesMotion ? SectionTransition.reduced : .smooth(duration: 0.5)) { reveal = 1 }
        }
    }

    /// From the first line down, as far as a window shows of them: past that they are simply there.
    private struct Unrolled: ViewModifier, Animatable {

        private static let reach: CGFloat = 640
        private static let edge : CGFloat = 120

        var reveal: CGFloat

        @Environment(\.accessibilityReduceMotion)
        private var reducesMotion

        var animatableData: CGFloat {
            get { reveal }
            set { reveal = newValue }
        }

        func body(content: Content) -> some View {
            content
                .opacity(reducesMotion ? reveal : 1)
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        Color.black
                            .frame(height: reveal == 1 || reducesMotion ? nil : reveal * Self.reach)
                        if reveal < 1, !reducesMotion {
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: Self.edge * min(1, reveal * 4))
                        }
                    }
                }
        }
    }
}
#endif
