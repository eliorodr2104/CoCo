#if os(macOS)
import AppKit
import SwiftUI

/// The text of `DiffCodeView`, as high as all of its lines: what it is in scrolls. What is taken from it goes to the composer as any piece of the chat does.
struct DiffLinesView: NSViewRepresentable {

    let changes : GitChangesViewModel
    let document: DiffDocument
    /// Its lines as another thread laid them out, for a view that is only made now.
    let laidOut : DiffTextLayout?
    let reviewed: Set<Int>
    let notes   : [DiffNote]
    let pieces  : PieceFlight

    @Environment(\.editorTypography)
    private var typography

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    func makeCoordinator() -> Coordinator {
        Coordinator(pieces: pieces, laidOut: laidOut)
    }

    func makeNSView(context: Context) -> DiffTextView {
        let text = context.coordinator.text
        // As high as its lines, where it is told to be.
        text.isVerticallyResizable = false
        text.autoresizingMask      = []
        return text
    }

    func updateNSView(_ text: DiffTextView, context: Context) {
        fill(text, context)
    }

    /// Asked before the view is updated, for lines it does not have yet.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView text: DiffTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }

        fill(text, context)
        return CGSize(width: width, height: text.height(forWidth: width))
    }

    private func fill(_ text: DiffTextView, _ context: Context) {
        context.coordinator.theme = theme
        text.changes = changes
        text.accent  = NSColor(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
        text.show(document, family: typography.family, pointSize: typography.diffPointSize, usesLigatures: typography.usesLigatures)
        // Those are of the file that is looked at. One that closes meanwhile keeps its own, and its height with them.
        if changes.selectedPath == document.path { text.show(reviewed: reviewed, notes: notes) }
    }

    /// Takes pieces out of the text: with its button, or by moving off with the selected words.
    @MainActor
    final class Coordinator {

        let text: DiffTextView
        var theme = CoCoTheme.graphite

        private let pieces: PieceFlight
        private let grip  : PieceGrip
        private var scrolling: (any NSObjectProtocol)?

        init(pieces: PieceFlight, laidOut: DiffTextLayout?) {
            self.pieces = pieces
            grip        = PieceGrip(flight: pieces)
            text        = DiffTextView.make(laidOut)
            text.onTake = { [weak self] piece, area in
                guard let self else { return }

                if let load = load(piece, area) {
                    pieces.send(load)
                } else {
                    _ = pieces.onTake(piece, nil)
                }
            }
            grip.find = { [weak self] event in self?.selection(under: event) }
            text.onEnclosed = { [weak self] clip in self?.follow(clip) }
        }

        isolated deinit {
            if let scrolling { NotificationCenter.default.removeObserver(scrolling) }
        }

        private func follow(_ clip: NSClipView?) {
            if let scrolling { NotificationCenter.default.removeObserver(scrolling) }
            scrolling = nil
            guard let clip else { return }

            clip.postsBoundsChangedNotifications = true
            scrolling = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak text] _ in
                MainActor.assumeIsolated { text?.followScroll() }
            }
        }

        private func selection(under event: NSEvent) -> PieceGrip.Source? {
            guard let window = text.window, event.window === window, let content = window.contentView,
                  content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow) === text,
                  text.isOnSelection(text.convert(event.locationInWindow, from: nil)),
                  let (piece, area) = text.selectedPiece
            else { return nil }

            return PieceGrip.Source(
                isLoose: true,
                load   : { [weak self] in self?.load(piece, area.intersection(self?.text.visibleRect ?? .null)) },
                onGrab : {},
                onDrop : { _ in }
            )
        }

        private func load(_ piece: MessageQuote, _ area: CGRect) -> PieceFlight.Load? {
            // Its place here does not dim, and no other row's either.
            pieces.onLift = { _ in }
            return PieceFlight.Load(
                piece,
                showing: text.backingAlignedRect(area, options: .alignAllEdgesNearest),
                of     : text,
                on     : TranscriptColors.codeSurface(theme),
                radius : 8
            )
        }
    }
}
#endif
