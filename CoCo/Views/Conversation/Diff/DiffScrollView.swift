#if os(macOS)
import AppKit
import SwiftUI

/// The scrolling text of `DiffCodeView`. What is taken from it goes to the composer as any piece of the chat does.
struct DiffScrollView: NSViewRepresentable {

    let changes : GitChangesViewModel
    let document: DiffDocument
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
        Coordinator(pieces: pieces)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let text   = context.coordinator.text
        let scroll = NSScrollView()
        scroll.drawsBackground       = false
        scroll.hasVerticalScroller   = true
        scroll.autohidesScrollers    = true
        scroll.verticalScrollElasticity = .allowed
        scroll.documentView          = text
        scroll.wantsLayer            = true
        // The last line can be read clear of the fade.
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets         = NSEdgeInsets(top: 0, left: 0, bottom: 20, right: 0)
        scroll.contentView.postsBoundsChangedNotifications = true
        context.coordinator.follow(scroll.contentView)
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        let text = context.coordinator.text
        context.coordinator.theme = theme
        if text.document != nil, text.document?.path != document.path, !MotionPreferences.reducesMotion {
            let fade = CATransition()
            fade.type     = .fade
            fade.duration = 0.18
            view.layer?.add(fade, forKey: kCATransition)
        }
        text.changes = changes
        text.accent  = NSColor(Color(theme.accentColorName).legible(in: colorScheme))
        text.show(document, family: typography.family, pointSize: CGFloat(max(10, typography.size - 1)))
        text.show(reviewed: reviewed, notes: notes)
    }

    /// Takes pieces out of the text: with its button, or by moving off with the selected words.
    @MainActor
    final class Coordinator {

        let text = DiffTextView.make()
        var theme = CoCoTheme.graphite

        private let pieces: PieceFlight
        private let grip  : PieceGrip
        private var scrolling: (any NSObjectProtocol)?

        init(pieces: PieceFlight) {
            self.pieces = pieces
            grip        = PieceGrip(flight: pieces)
            text.onTake = { [weak self] piece, area in
                guard let self else { return }

                if let load = load(piece, area) {
                    pieces.send(load)
                } else {
                    _ = pieces.onTake(piece, nil)
                }
            }
            grip.find = { [weak self] event in self?.selection(under: event) }
        }

        isolated deinit {
            if let scrolling { NotificationCenter.default.removeObserver(scrolling) }
        }

        func follow(_ clip: NSClipView) {
            scrolling = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak text] _ in
                MainActor.assumeIsolated {
                    text?.placePill()
                    text?.placeReview()
                }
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
