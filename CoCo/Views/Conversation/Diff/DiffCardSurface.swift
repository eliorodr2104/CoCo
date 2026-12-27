#if os(macOS)
import SwiftUI

/// One opening of the diff's glass, from the words it grows out of to its place over the composer, as wide as it.
///
/// As a quote's card, it lies still in its place from the start and the outline uncovers it. The composer stays as it
/// is: nothing here takes the keyboard, and a press on the field does not close it.
struct DiffCardSurface: View {

    static let flight          = Spring(response: 0.34, dampingRatio: 0.84)
    private static let closing = Animation.spring(response: 0.28, dampingFraction: 0.95)
    private static let reduced = Animation.easeOut(duration: 0.11)
    /// Taller than this it would only be further to read across.
    private static let maximumHeight: CGFloat = 640
    private static let wordsRadius  : CGFloat = 6

    let model  : DiffCardModel
    let card   : DiffCardModel.Card
    let changes: GitChangesViewModel
    let pieces : PieceFlight
    /// The rows above the composer's field, from the corner of this card's view.
    let shelf  : CGRect
    /// The top of the conversation, from the same corner as `shelf`.
    let top    : CGFloat
    /// Where that corner is in the window.
    let space  : CardCorner

    @State
    private var outline: QuoteOutline

    /// The words it comes from, or goes back into.
    @State
    private var origin: QuoteOrigin?

    @State
    private var showsWords = true

    @State
    private var showsContent = false

    /// How far around the glass its light has run, once it is at rest.
    @State
    private var glint: CGFloat = 0

    @State
    private var fadesGlint = false

    @Environment(\.cocoTheme)
    private var theme

    /// Nothing at all, for one that comes from nowhere or that may not fly.
    @State
    private var isVisible: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        model  : DiffCardModel,
        card   : DiffCardModel.Card,
        changes: GitChangesViewModel,
        pieces : PieceFlight,
        shelf  : CGRect,
        top    : CGFloat,
        space  : CardCorner
    ) {
        self.model   = model
        self.card    = card
        self.changes = changes
        self.pieces  = pieces
        self.shelf   = shelf
        self.top     = top
        self.space   = space
        let origin   = card.words()?.seen(from: space.corner)
        _origin      = State(initialValue: origin)
        _outline     = State(initialValue: origin.map { Self.outline(around: $0) } ?? .zero)
        _isVisible   = State(initialValue: origin != nil && !MotionPreferences.reducesMotion)
    }

    /// Where it is once open.
    private var place: CGRect { Self.place(in: QuoteCardPlacement.area(above: shelf, top: top)) }

    /// As high as there is room for, up to a limit, and never after what is in it: that is read again and again, and
    /// each comparison has its own, so the glass would jump from one to the next. What is longer scrolls in it.
    static func place(in area: CGRect) -> CGRect {
        let height = min(area.height, maximumHeight)
        return CGRect(x: area.minX, y: area.maxY - height, width: area.width, height: height).integral
    }

    /// All the glass can go over. Everything is laid out from its corner.
    private var stage: CGRect {
        place.union(origin?.bounds ?? .null).insetBy(dx: -8, dy: -8).integral
    }

    var body: some View {
        let stage = stage
        let place = place
        let shape = QuoteCardShape(outline: outline.offset(by: CGPoint(x: -stage.minX, y: -stage.minY)))

        ZStack(alignment: .topLeading) {
            Color.clear
            DiffCardContent(changes: changes, pieces: pieces, isShown: showsContent, onClose: model.cancel)
                .background {
                    OutsideDismissal(
                        isActive : model.phase == .open,
                        onDismiss: model.cancel,
                        onOutside: closeOverChat,
                        onArrow  : { changes.step(by: $0) }
                    )
                }
                .frame(width: place.width, height: place.height)
                .opacity(showsContent || model.phase == .open ? 1 : 0)
                .offset(x: place.minX - stage.minX, y: place.minY - stage.minY)
        }
        .clipShape(shape)
        .frame(width: stage.width, height: stage.height, alignment: .topLeading)
        .contentShape(shape)
        .modifier(QuoteCardGlass(shape: shape, hasEdge: true, isVisible: isVisible))
        .overlay {
            if model.isLit { light(around: shape) }
        }
        // Over the glass and not in it, which would cut them.
        .overlay(alignment: .topLeading) {
            if let origin, let picture = origin.picture {
                Image(nsImage: picture)
                    .opacity(showsWords ? 1 : 0)
                    .offset(x: origin.bounds.minX - stage.minX, y: origin.bounds.minY - stage.minY)
                    .opacity(isVisible ? 1 : 0)
                    .glassEffect(.identity, in: Rectangle())
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .offset(x: stage.minX, y: stage.minY)
        .allowsHitTesting(model.phase == .open)
        .onAppear(perform: open)
        // Only with the window and the composer, which it goes along with at once.
        .onChange(of: place) {
            if model.phase == .open { outline = Self.outline(of: place) }
        }
        .onChange(of: model.phase) {
            if model.phase == .returning { goBack() }
        }
    }

    private static func outline(around words: QuoteOrigin) -> QuoteOutline {
        QuoteOutline(words.bounds.insetBy(dx: -7, dy: -3), radius: wordsRadius)
    }

    private static func outline(of place: CGRect) -> QuoteOutline {
        QuoteOutline(place, radius: QuoteCardContent.radius)
    }

    /// A press on the chat it is over closes it. One beside the chat or on the composer goes on with both open.
    private func closeOverChat() {
        guard let event = NSApp.currentEvent, let content = event.window?.contentView else { return }

        // From the whole window: the chat goes on under the toolbar, whose words are not the chat's.
        let window  = content.superview ?? content
        let pressed = window.hitTest(window.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
        if Self.closes(pressed) { model.cancel() }
    }

    /// Not on words that open it: they close it by themselves as the press ends, and would find it closed and open it
    /// again.
    static func closes(_ pressed: NSView?) -> Bool {
        let around = sequence(first: pressed) { $0?.superview }
        return around.contains { $0 is TranscriptCollectionView } && !around.contains { $0 is ChangesLink }
    }

    /// The light that runs around the glass once it is in its place, both ways from the corner over `Details`, and goes
    /// out. Its line is the inner half of one twice as wide, as the glass's own edge under it.
    private func light(around shape: QuoteCardShape) -> some View {
        let accent = Color(theme.accentColorName)
        let edge   = DiffCardEdge(outline: shape.outline, run: glint)

        return ZStack {
            edge.stroke(accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .blur(radius: 5)
                .opacity(0.8)
            edge.stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .clipShape(shape)
        }
        .opacity(fadesGlint ? 0 : 1)
        // Glass of its own that shows none, or it would be under the card's: only what is past the edge would be seen.
        .glassEffect(.identity, in: Rectangle())
        .glassEffectTransition(.identity)
        .transition(.identity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Motion

    private func open() {
        guard isVisible else {
            outline    = Self.outline(of: place)
            showsWords = false
            withAnimation(Self.reduced) {
                isVisible    = true
                showsContent = true
            }
            return
        }

        withAnimation(.easeOut(duration: 0.14)) { showsWords = false }
        withAnimation(.spring(Self.flight)) { outline = Self.outline(of: place) }
        // What is on the glass comes together on the way: the words over the files, the files one by one, the lines of
        // the one that is open.
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            if model.phase == .open { showsContent = true }
        }
        // No edge of the glass goes further than its stage is long.
        let rest = Self.flight.rest(over: max(stage.width, stage.height))
        Task {
            try? await Task.sleep(for: rest)
            shine()
        }
    }

    /// Not on glass that is on its way back already.
    private func shine() {
        guard !reducesMotion else { return }

        model.light(card.id)
        guard model.isLit else { return }

        // Not a spring, which would still be a little short of the last corner as the light goes out.
        withAnimation(.easeInOut(duration: 0.62), completionCriteria: .logicallyComplete) {
            glint = 1
        } completion: {
            withAnimation(.easeOut(duration: 0.35), completionCriteria: .logicallyComplete) {
                fadesGlint = true
            } completion: {
                model.putOut(card.id)
            }
        }
    }

    private func goBack() {
        guard !reducesMotion, let words = card.words()?.seen(from: space.corner) else {
            withAnimation(Self.reduced, completionCriteria: .logicallyComplete) {
                isVisible = false
            } completion: {
                model.close(card.id)
            }
            return
        }

        origin = words
        withAnimation(.easeIn(duration: 0.1)) { showsContent = false }
        withAnimation(.easeIn(duration: 0.12).delay(0.12)) { showsWords = true }
        withAnimation(Self.closing, completionCriteria: .logicallyComplete) {
            outline = Self.outline(around: words)
        } completion: {
            model.close(card.id)
        }
    }
}
#endif
