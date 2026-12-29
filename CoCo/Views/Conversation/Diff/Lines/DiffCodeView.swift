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

    /// Whether another thread lays its lines out, which it does as they open and only for many: from then on they
    /// change where they are.
    @State
    private var isAwaiting: Bool

    @State
    private var laidOut: DiffTextLayout?

    /// The room for the lines that are awaited.
    @State
    private var width: CGFloat = 0

    @Environment(\.editorTypography)
    private var typography

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(changes: GitChangesViewModel, document: DiffDocument, pieces: PieceFlight, isShown: Bool) {
        self.changes  = changes
        self.document = document
        self.pieces   = pieces
        self.isShown  = isShown
        _isAwaiting   = State(initialValue: DiffTextLayout.isLong(document))
    }

    var body: some View {
        let accent = Color(theme.accentColorName).legible(in: colorScheme, on: theme)

        VStack(spacing: 0) {
            if isAwaiting {
                // As high as they are at least, which puts what is under them out of sight from the start.
                Color.clear
                    .frame(height: CGFloat(document.lines.count) * DiffTextView.lineHeight)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
                    .task(id: width) { await layOut() }
            } else {
                DiffLinesView(
                    changes : changes,
                    document: document,
                    laidOut : laidOut,
                    reviewed: changes.reviewedHunks,
                    notes   : changes.notesShown,
                    pieces  : pieces
                )
            }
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
        .onChange(of: isShown && !isAwaiting, initial: true) {
            guard isShown, !isAwaiting else { return }

            withAnimation(reducesMotion ? SectionTransition.reduced : .smooth(duration: 0.5)) { reveal = 1 }
        }
    }

    private func layOut() async {
        guard width > 0 else { return }

        let layout = await DiffTextLayout.laidOut(
            document,
            family       : typography.family,
            pointSize    : typography.diffPointSize,
            usesLigatures: typography.usesLigatures,
            width        : width
        )
        guard !Task.isCancelled else { return }

        laidOut    = layout
        isAwaiting = false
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
