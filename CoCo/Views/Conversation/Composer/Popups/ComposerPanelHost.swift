#if os(macOS)
import AppKit
import SwiftUI

/// Draws the composer's body and lets a panel grow out of it.
///
/// There is one outline and one sheet of glass: a panel is the top edge swelling, rising into a column
/// and spreading. The panel's content lies still in its final place and that same outline uncovers it,
/// so neither it nor the text field below ever slides.
struct ComposerPanelHost: ViewModifier {

    /// Room kept between the panel and the top of the window's content.
    private static let margin: CGFloat = 16
    /// How far the body reaches out for what is about to be dropped on it.
    private static let dropSwell: CGFloat = 6

    let panel   : ComposerPanel?
    /// The room of the strips on the box, and how much of it they have risen to.
    let shoulder: CGFloat
    let rise    : CGFloat
    /// Points the whole body bulges past its edges.
    let swell   : CGFloat
    let rim     : ComposerRim
    /// Files are being read and their cards are not in the body yet.
    let isTakingIn: Bool
    /// The last steered message to join the conversation, of each model that shows its own.
    let steers    : [ComposerSteerIntake]
    /// Quotes that came down into their row so far.
    let landings  : Int
    let onAttach  : (([AttachmentSource]) -> Void)?

    /// A file held over the body or near it.
    @State
    private var drag: ComposerDrag?

    /// Where the light fell last. It outlives the drag, so the light can go out where it was.
    @State
    private var light: ComposerDrag?

    /// The file the glass is taking in.
    @State
    private var absorbed: ComposerAbsorption.Drop?

    /// The steered message sinking into the glass.
    @State
    private var melting: ComposerMelt.Path?

    @State
    private var melt: CGFloat = 0

    @State
    private var intakes = 0

    @State
    private var bulge = ComposerBulge()

    /// The panel on screen, kept until its closing ends.
    @State
    private var shown: ComposerPanel?

    @State
    private var size: CGSize = .zero

    @State
    private var isContentVisible = false

    /// The edge is still flat, so opening starts from its swelling. A panel caught while closing, or
    /// swapped for another, goes on from where the glass is.
    @State
    private var startsFromRest = true

    @State
    private var isClosing = false

    /// The body giving a little as it takes a panel back.
    @State
    private var settle: CGFloat = 0

    @State
    private var motion: Task<Void, Never>?

    /// The body, strips included, in window space.
    @State
    private var frame: CGRect = .zero

    @State
    private var topInset: CGFloat = 0

    @State
    private var eventMonitor: Any?

    @State
    private var windowMarker = NSView()

    /// Pieces of the chat, which the glass feels coming as it does files.
    @Environment(PieceFlight.self)
    private var pieces: PieceFlight?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var shape: ComposerBodyShape {
        ComposerBodyShape(bulge: bulge, shoulder: shoulder, rise: rise)
            .inset(by: -swell - settle - (isHeld && !reducesMotion ? Self.dropSwell : 0))
    }

    /// The outline without the panel. What is in the box never leaves it, and a rounded rectangle is clipped for far
    /// less than the outline a panel rises in, which is a mask.
    private var box: ComposerBodyShape {
        var box   = shape
        box.bulge = ComposerBulge()
        return box
    }

    private var litRim: ComposerRim {
        var lit     = rim
        lit.intakes = intakes
        return lit
    }

    private var isDropTarget: Bool {
        drag?.isOver ?? false
    }

    /// The glass has hold of a file, over it or just let go on it. Blur, swelling, rim and light all follow
    /// this alone. It ends in the very update that puts the file's card in the body, so they leave on the
    /// animation that makes the body taller, in the outline it has at each frame.
    private var isHeld: Bool {
        isDropTarget || isAbsorbing
    }

    /// Whether what is on the glass goes out of focus. Not under a piece of the chat: it goes among those words.
    private var recedes: Bool {
        isHeld && pieces?.load == nil
    }

    private var isAbsorbing: Bool {
        absorbed != nil && isTakingIn
    }

    private var available: CGSize {
        CGSize(
            width : max(frame.width - 2 * ComposerBodyShape.shoulderInset(at: shoulder), 0),
            height: max(frame.minY - topInset - Self.margin, 0)
        )
    }

    func body(content: Content) -> some View {
        content
            .modifier(Recede(isAway: recedes))
            // The blur spreads what is near an edge past it.
            .clipShape(box)
            // Inside the view the glass belongs to: laid over it, the panel would end up behind the glass.
            .overlay {
                panelLayer
            }
            .overlay {
                dropLayer
            }
            .overlay {
                if let melting {
                    ComposerMelt(shape: shape, path: melting, progress: melt)
                        .id(intakes)
                        .transition(.identity)
                }
            }
            // Inside the glass too, over the text field. The glass's content is laid out above whatever is
            // around it, and there the field would take the drag for itself: a file from the Finder also
            // carries its name as text, which the field accepts.
            .overlay {
                if onAttach != nil {
                    // Up to the top of an open panel, and a little past the body on every side.
                    ComposerDropTarget(
                        onMove: { point in
                            track(point.map(placeInBody))
                        },
                        onDrop: { sources, point in
                            absorb(sources, at: placeInBody(point))
                        }
                    )
                    .padding(.top, -bulge.height)
                    .padding(-ComposerDrag.reach)
                }
            }
            .modifier(
                ComposerBody(
                    shape: shape,
                    rim  : litRim
                )
            )
            .background {
                WindowMarker(view: windowMarker)
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                self.frame = frame
                refreshTopInset()
                follow()
            }
            .onChange(of: shoulder) {
                follow()
            }
            .onChange(of: isTakingIn) {
                guard !isTakingIn, absorbed != nil else { return }

                Task {
                    try? await Task.sleep(for: ComposerAbsorption.rest)
                    putOutLight()
                }
            }
            .onChange(of: steers) { old, new in
                if let steer = new.first(where: { !old.contains($0) }) {
                    takeIn(steer)
                }
            }
            .onChange(of: landings) {
                let row = frame.height - shoulder + ComposerTab.height / 2
                close(in: ComposerMelt.Path(message: nil, from: row, to: row))
                recoil()
            }
            .onChange(of: pieces?.pointer) { _, point in
                let isOver = track(point.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) })
                // Let go, it is read once more, after this.
                if point != nil { pieces?.isOverComposer = isOver }
            }
            .onChange(of: pieces?.landings) {
                guard let pieces else { return }

                let rise = frame.maxY - pieces.landing.y
                close(in: ComposerMelt.Path(message: nil, from: rise, to: rise, x: pieces.landing.x - frame.minX))
                recoil()
            }
            .onChange(of: panel?.id) {
                if let panel {
                    present(panel)
                } else {
                    dismiss()
                }
            }
            .onAppear {
                if let panel {
                    present(panel)
                }
            }
            .onDisappear {
                motion?.cancel()
                stopMonitoring()
                shown = nil
                bulge = ComposerBulge()
                panel?.close()
            }
    }

    @ViewBuilder
    private var panelLayer: some View {
        // The latest content while it is open, the last one while it closes.
        if let shown, let panel = panel?.id == shown.id ? panel : shown {
            Color.clear
                .overlay(alignment: .topLeading) {
                    panel.content(available)
                        .contentShape(Rectangle())
                        .onGeometryChange(for: CGSize.self) { proxy in
                            proxy.size
                        } action: { measured in
                            size = measured
                            guard self.panel?.id == shown.id else { return }

                            if !isContentVisible {
                                open(shown)
                            } else if shown.id == .commands, !reducesMotion {
                                // Its list changes under each letter: the outline closes in on it, and the rows lie still.
                                withAnimation(.spring(duration: 0.24, bounce: 0.08)) {
                                    follow()
                                }
                            } else {
                                follow()
                            }
                        }
                        .id(shown.id)
                        .opacity(isContentVisible ? 1 : 0)
                        .allowsHitTesting(self.panel != nil)
                        .fixedSize()
                        // No footprint of its own: the panel stands on the edge and never sizes the box.
                        .frame(width: 0, height: 0, alignment: .bottomLeading)
                        .offset(x: place(of: shown).left)
                }
                .modifier(Recede(isAway: isHeld))
                .clipShape(shape)
        }
    }

    /// Where `panel` stands once open, level with the shoulder's side when the box has one.
    private func place(of panel: ComposerPanel) -> ComposerBulge {
        let inset = ComposerBodyShape.shoulderInset(at: shoulder)
        var place = ComposerBulge.panel(
            size,
            at: centre(of: panel) - inset,
            in: frame.width - 2 * inset
        )
        place.left  += inset
        place.right += inset
        return place
    }

    private func centre(of panel: ComposerPanel) -> CGFloat {
        panel.anchor.midX - frame.minX
    }

    // MARK: - Drop

    @ViewBuilder
    private var dropLayer: some View {
        if let light {
            ZStack {
                ComposerDropLight(
                    shape: shape,
                    x    : light.x,
                    rise : light.rise,
                    // The absorption has a light of its own, and the words a piece goes among stay readable.
                    glow : absorbed == nil ? (drag?.closeness ?? 0) * (pieces?.load == nil ? 1 : 0.4) : 0
                )
                shape
                    .strokeBorder(.primary.opacity(0.2), lineWidth: 1)
                    .opacity(isHeld ? 1 : 0)
                Label("Drop to attach", systemImage: "paperclip")
                    .font(.system(size: 14, weight: .medium))
                    .opacity(isDropTarget && recedes ? 1 : 0)
                    // Gone before the words under it are sharp again, and at once where the file sinks.
                    .animation(isHeld ? nil : .easeOut(duration: 0.07), value: isDropTarget)
                    .accessibilityHidden(!isDropTarget || !recedes)
                if let absorbed, !reducesMotion {
                    ComposerAbsorption(
                        shape   : shape,
                        drop    : absorbed,
                        progress: isTakingIn ? 0 : 1
                    )
                    .transition(.identity)
                }
            }
            .allowsHitTesting(false)
            // It leaves once everything in it is out, so nothing is left behind in an old outline.
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
    }

    private func putOutLight() {
        guard drag == nil, !isAbsorbing else { return }

        absorbed = nil
        light    = nil
    }

    private func placeInBody(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: point.x - ComposerDrag.reach,
            y: point.y - ComposerDrag.reach - bulge.height
        )
    }

    /// Follows a file held at `point` and tells whether it can be let go there.
    private func track(_ point: CGPoint?) -> Bool {
        let next = point.flatMap { ComposerDrag(at: $0, over: shape, in: frame.size) }
        guard next != drag else { return isDropTarget }

        // Coming, going and crossing the edge are felt; between them the light only keeps up.
        let isCrossing = next?.isOver != drag?.isOver
        let animation: Animation? = switch (isCrossing, reducesMotion) {
            case (true, false) : .spring(duration: 0.3, bounce: 0.15)
            case (true, true)  : .easeOut(duration: 0.15)
            case (false, false): .interactiveSpring(response: 0.14, dampingFraction: 0.9)
            case (false, true) : nil
        }
        withAnimation(animation) {
            drag = next
            if let next {
                light    = next
                absorbed = nil
            }
        } completion: {
            putOutLight()
        }
        return next?.isOver ?? false
    }

    private func absorb(
        _ sources: [AttachmentSource],
        at point : CGPoint
    ) {
        onAttach?(sources)
        if let held = ComposerDrag(at: point, over: shape, in: frame.size) {
            light    = held
            absorbed = ComposerAbsorption.Drop(drag: held, source: sources.first)
        }
        drag = nil
    }

    // MARK: - Steer

    /// The row is gone from the shoulder already, which may be closing: from here on it is only light.
    private func takeIn(_ steer: ComposerSteerIntake) {
        guard !reducesMotion else { return }

        let row  = min(steer.row, ComposerTabShade.visibleRows - 1)
        let box  = frame.height - shoulder
        close(
            in: ComposerMelt.Path(
                message: steer.message,
                from   : frame.height - (CGFloat(row) + 0.5) * ComposerTab.height,
                to     : max(box - 34, box / 2)
            )
        )
        recoil(after: 0.16)
    }

    /// The ring of light closing where the glass takes something in, and the rim answering it.
    private func close(in path: ComposerMelt.Path) {
        melting  = path
        melt     = 0
        intakes += 1
        let id   = intakes
        withAnimation(.spring(response: 0.42, dampingFraction: 0.95), completionCriteria: .logicallyComplete) {
            melt = 1
        } completion: {
            guard id == intakes else { return }

            melting = nil
        }
    }

    // MARK: - Motion

    /// The body giving a little under what it just took in.
    private func recoil(after delay: Double = 0) {
        withAnimation(.easeOut(duration: 0.07).delay(delay)) {
            settle = 1.5
        } completion: {
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) {
                settle = 0
            }
        }
    }

    private func present(_ panel: ComposerPanel) {
        refreshTopInset()
        startMonitoring()
        isClosing = false
        guard shown?.id != panel.id else {
            // Reopened while it was still closing: its size is known already.
            open(panel)
            return
        }

        startsFromRest = shown == nil
        if startsFromRest {
            bulge = .rest(at: centre(of: panel))
        }
        motion?.cancel()
        motion = Task {
            // The old content leaves before the glass slides over to the new one.
            if isContentVisible, !reducesMotion {
                withAnimation(.easeIn(duration: 0.07)) {
                    isContentVisible = false
                }
                try? await Task.sleep(for: .seconds(0.07))
                guard !Task.isCancelled else { return }
            }
            isContentVisible = false
            // Measuring the new content opens it.
            shown = panel
        }
    }

    private func open(_ panel: ComposerPanel) {
        motion?.cancel()
        let target = place(of: panel)
        guard !reducesMotion else {
            bulge            = target
            isContentVisible = true
            return
        }

        let centre = centre(of: panel)
        motion = Task {
            if startsFromRest {
                startsFromRest = false
                withAnimation(.easeOut(duration: 0.09)) {
                    bulge = .swelling(at: centre)
                }
                try? await Task.sleep(for: .seconds(0.08))
                guard !Task.isCancelled else { return }

                withAnimation(.spring(duration: 0.2, bounce: 0.1)) {
                    bulge = .column(towards: target, at: centre)
                }
                try? await Task.sleep(for: .seconds(0.08))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.spring(duration: 0.32, bounce: 0.16)) {
                bulge = place(of: panel)
            }
            withAnimation(.easeOut(duration: 0.14).delay(0.1)) {
                isContentVisible = true
            }
        }
    }

    /// Keeps an open panel in its place when the window or its content changes size.
    private func follow() {
        guard isContentVisible, let shown, panel?.id == shown.id else { return }

        let place = place(of: shown)
        if place != bulge {
            bulge = place
        }
    }

    private func dismiss() {
        motion?.cancel()
        stopMonitoring()
        isClosing = true
        guard let shown else { return }
        guard !reducesMotion else {
            isContentVisible = false
            bulge            = ComposerBulge()
            self.shown       = nil
            return
        }

        withAnimation(.easeIn(duration: 0.07)) {
            isContentVisible = false
        }
        withAnimation(
            .spring(duration: 0.24, bounce: 0),
            completionCriteria: .logicallyComplete
        ) {
            bulge = .rest(at: centre(of: shown))
        } completion: {
            // Another panel may have opened before the edge was still.
            guard isClosing else { return }

            self.shown = nil
            recoil()
        }
    }

    // MARK: - Window

    private func refreshTopInset() {
        guard let window = windowMarker.window,
              let height = window.contentView?.bounds.height else {
            topInset = 0
            return
        }
        topInset = max(height - window.contentLayoutRect.maxY, 0)
    }

    /// Escape and clicks outside close the panel, whatever has the keyboard.
    private func startMonitoring() {
        guard eventMonitor == nil else { return }

        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { event in
            guard let panel, event.window === windowMarker.window else { return event }

            if event.type == .keyDown {
                guard event.keyCode == 53 else { return event }

                panel.close()
                return nil
            }
            guard let height = event.window?.contentView?.bounds.height else { return event }

            // From AppKit's window space, which grows upward, to SwiftUI's.
            let point = CGPoint(x: event.locationInWindow.x, y: height - event.locationInWindow.y)
            let area  = CGRect(
                x     : frame.minX + bulge.left,
                y     : frame.minY - bulge.height,
                width : bulge.right - bulge.left,
                height: bulge.height
            )
            if !area.contains(point), !panel.isOnControl(point) {
                panel.close()
            }
            return event
        }
    }

    private func stopMonitoring() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
    }

    /// What is on the glass going out of focus while a file is held over it.
    private struct Recede: ViewModifier {

        let isAway: Bool

        func body(content: Content) -> some View {
            content
                .blur(radius: isAway ? 9 : 0)
                .opacity(isAway ? 0.6 : 1)
        }
    }

    private struct WindowMarker: NSViewRepresentable {

        let view: NSView

        func makeNSView(context: Context) -> NSView {
            view
        }

        func updateNSView(
            _ view : NSView,
            context: Context
        ) {}
    }
}
#endif
