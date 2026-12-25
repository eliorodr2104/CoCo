#if os(macOS)
import SwiftUI

/// One opening of a quote's card, from the words it grows out of to where it goes in the end.
///
/// The card lies still in its place from the start and the outline uncovers it, as the composer's panels
/// do. The quoted words come off the selection first and go to their place at its top, and the glass opens
/// around them: the same words, so there is one of each at any time.
struct QuoteCardSurface: View {

    private static let opening   = Animation.spring(response: 0.34, dampingFraction: 0.84)
    private static let closing   = Animation.spring(response: 0.28, dampingFraction: 0.95)
    private static let landing   = Animation.spring(response: 0.3, dampingFraction: 0.92)
    private static let reduced   = Animation.easeOut(duration: 0.11)
    private static let flight    = Animation.linear(duration: 0.46)
    private static let flightBack = Animation.linear(duration: 0.3)
    private static let rowRadius : CGFloat = 12

    let model: QuoteCardModel
    let card : QuoteCardModel.Card
    /// The rows above the composer's field, from the corner in `space`: as high as they are now, or as nothing.
    let shelf: CGRect
    /// The top of the conversation, from the same corner.
    let top  : CGFloat
    /// Where that corner is in the window.
    let space: CardCorner

    @State
    private var outline: QuoteOutline

    /// Where the card is once open.
    @State
    private var place: CGRect?

    /// Where the words were as the card opened, or null for a card that comes from nowhere.
    @State
    private var source: CGRect

    /// What the glass comes from, or goes back to.
    @State
    private var origin: QuoteOrigin?

    @State
    private var showsOrigin = true

    @State
    private var showsContent = false

    /// Where the card's own words are, unless they are scrolled.
    @State
    private var passage: QuotePassageLayout?

    /// The words while they are neither on the page nor in the card.
    @State
    private var lift: QuoteLift?

    @State
    private var liftProgress = 0.0

    @State
    private var isOpened = false

    /// Not once the card is a part of the composer.
    @State
    private var hasEdge = true

    /// Nothing at all, for a card that comes from nowhere or that may not fly.
    @State
    private var isVisible: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.displayScale)
    private var displayScale

    init(
        model: QuoteCardModel,
        card : QuoteCardModel.Card,
        shelf: CGRect,
        top  : CGFloat,
        space: CardCorner
    ) {
        self.model = model
        self.card  = card
        self.shelf = shelf
        self.top   = top
        self.space = space
        let origin = card.origin?.seen(from: space.corner)
        _source    = State(initialValue: origin?.bounds ?? .null)
        _origin    = State(initialValue: origin)
        _outline   = State(initialValue: origin.map { Self.outline(of: $0) } ?? .zero)
        _isVisible = State(initialValue: origin.map { !MotionPreferences.reducesMotion && !($0.picture != nil && MotionPreferences.reducesTransparency) } ?? false)
    }

    private var area: CGRect {
        QuoteCardPlacement.area(above: shelf, top: top)
    }

    /// The row a quote has in the composer, next to the field.
    private var row: CGRect {
        CGRect(
            x     : shelf.minX + ComposerBodyShape.shoulderInset,
            y     : shelf.maxY - ComposerTab.height,
            width : shelf.width - 2 * ComposerBodyShape.shoulderInset,
            height: ComposerTab.height
        )
    }

    /// All the glass can go over. Everything is laid out from its corner.
    private var stage: CGRect {
        CGRect(
            x     : shelf.minX,
            y     : top,
            width : shelf.width,
            height: max(shelf.maxY - top, 0)
        )
        .union(source)
        .insetBy(dx: -8, dy: -8)
        // On whole points, as the words are drawn from its corner.
        .integral
    }

    var body: some View {
        let stage = stage
        let shape = QuoteCardShape(outline: outline.offset(by: CGPoint(x: -stage.minX, y: -stage.minY)))

        ZStack(alignment: .topLeading) {
            Color.clear
            content
                .offset(x: (place?.minX ?? stage.minX) - stage.minX, y: (place?.minY ?? stage.minY) - stage.minY)
        }
        .clipShape(shape)
        .frame(width: stage.width, height: stage.height, alignment: .topLeading)
        .contentShape(shape)
        .modifier(QuoteCardGlass(shape: shape, hasEdge: hasEdge, isVisible: isVisible))
        // Not in the card's glass, which cuts what is past its edge, but as glass of its own that shows none:
        // anything else here would be under the card.
        .overlay {
            ZStack(alignment: .topLeading) {
                Color.clear
                if let origin, let picture = origin.picture {
                    Image(nsImage: picture)
                        .opacity(showsOrigin ? 1 : 0)
                        .offset(x: origin.bounds.minX - stage.minX, y: origin.bounds.minY - stage.minY)
                }
                QuoteLiftView(
                    lift    : lift,
                    corner  : stage.origin,
                    progress: liftProgress,
                    card    : place?.origin ?? stage.origin
                )
            }
            .opacity(isVisible ? 1 : 0)
            .glassEffect(.identity, in: Rectangle())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .offset(x: stage.minX, y: stage.minY)
        .allowsHitTesting(model.phase == .open)
        .onChange(of: shelf) { old, new in
            follow(from: old, to: new)
        }
        .onChange(of: model.phase) {
            switch model.phase {
                case .open     : break
                case .returning: goBack()
                case .landing  : land()
            }
        }
    }

    private var content: some View {
        QuoteCardContent(
            quote       : card.quote,
            isNew       : card.isNew,
            showsPassage: lift == nil,
            note        : Bindable(model).note,
            onLayout    : { layout in
                passage = layout
                if place != nil { open() }
            },
            onRemove    : model.remove,
            onCancel    : model.cancel,
            onSave      : model.save
        )
        .background {
            OutsideDismissal(
                isActive : model.phase == .open,
                onDismiss: model.cancel,
                onOutside: model.clickOutside,
                onConfirm: model.save
            )
        }
        .frame(width: QuoteCardPlacement.width(in: area))
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            place(size)
        }
        .opacity(showsContent ? 1 : 0)
    }

    private static func outline(of origin: QuoteOrigin) -> QuoteOutline {
        origin.picture == nil
            ? QuoteOutline(origin.bounds, radius: rowRadius)
            : QuoteOutline(selection: origin.lines)
    }

    private static func outline(of place: CGRect) -> QuoteOutline {
        QuoteOutline(place, radius: QuoteCardContent.radius)
    }

    // MARK: - Motion

    /// The card opens once its size is known, and grows with its note from then on.
    private func place(_ size: CGSize) {
        guard model.phase == .open, size.height > 0 else { return }

        let next = QuoteCardPlacement.frame(of: size, over: source.isNull ? nil : source, keeping: place, in: area)
        guard next != place else { return }

        let isOpening = place == nil
        guard isOpening else {
            withAnimation(reducesMotion ? nil : ComposerBar.stripAnimation) {
                place   = next
                outline = Self.outline(of: next)
            }
            return
        }

        place = next
        guard isVisible else {
            isOpened     = true
            outline      = Self.outline(of: next)
            showsOrigin  = false
            showsContent = true
            withAnimation(Self.reduced) {
                isVisible = true
            }
            return
        }
        if passage != nil {
            open()
        } else {
            // Its words are placed in the same pass, or not at all.
            Task {
                try? await Task.sleep(for: .seconds(0.05))
                open()
            }
        }
    }

    private func open() {
        guard !isOpened, isVisible, model.phase == .open else { return }

        isOpened  = true
        let flies = takeWords(from: origin)
        if flies {
            withAnimation(Self.flight, completionCriteria: .logicallyComplete) {
                liftProgress = 1
            } completion: {
                // The card's own words are where these came to rest.
                if model.phase == .open { lift = nil }
            }
        }
        withAnimation(.easeOut(duration: 0.14)) {
            showsOrigin = false
        }
        withAnimation(.easeOut(duration: 0.16).delay(flies ? 0.16 : 0.1)) {
            showsContent = true
        }
        // The steps of the selection fill up first, and the block they make opens into the card.
        // Not before the words are off the page.
        withAnimation(.easeOut(duration: 0.1).delay(flies ? 0.03 : 0)) {
            outline = QuoteOutline(outline.bounds, radius: 8)
        }
        Task {
            try? await Task.sleep(for: .seconds(flies ? 0.06 : 0.05))
            guard model.phase == .open, model.card?.id == card.id, let place else { return }

            withAnimation(Self.opening) {
                outline = Self.outline(of: place)
            }
        }
    }

    /// Puts the words the page and the card both show in the air over `origin`, with neither having them.
    private func takeWords(from origin: QuoteOrigin?) -> Bool {
        guard var origin, let passage, !reducesTransparency, QuoteLiftRenderer.shared != nil else { return false }

        let pairs = QuoteWord.pairs(from: origin.words, to: passage.words)
            .filter { !origin.words[$0.source].frame.isNull }
        let source = Dictionary(uniqueKeysWithValues: pairs.map { ($0.target, origin.words[$0.source].frame) })
        guard !pairs.isEmpty,
              let picture = QuotePassageText.picture(
                  of         : QuoteCardContent.shownText(of: card.quote),
                  size       : passage.size,
                  colorScheme: colorScheme,
                  scale      : displayScale
              ),
              let extract = origin.extract(pairs.map(\.source))
        else { return false }

        origin.picture = extract.rest
        self.origin    = origin
        lift           = QuoteLift(
            words     : QuoteLift.routed(
                passage.words.enumerated().map { QuoteLift.Word(page: source[$0.offset] ?? .null, card: $0.element.frame) },
                to: place?.origin ?? .zero
            ),
            pageGlyphs: extract.glyphs,
            pageFrame : extract.frame,
            cardGlyphs: picture,
            cardSize  : passage.size,
            scale     : displayScale
        )
        return true
    }

    /// Keeps the card in its place over the conversation when the composer grows or the window changes size.
    private func follow(from old: CGRect, to new: CGRect) {
        guard model.phase == .open, let place else { return }

        let next = QuoteCardPlacement.frame(
            of     : place.size,
            over   : nil,
            keeping: place.offsetBy(dx: new.midX - old.midX, dy: 0),
            in     : area
        )
        guard next != place else { return }

        self.place = next
        outline    = Self.outline(of: next)
    }

    private func goBack() {
        guard !reducesMotion, !(reducesTransparency && card.origin?.picture != nil), let origin = card.goesBack()?.seen(from: space.corner) else {
            fade()
            return
        }

        guard origin.picture != nil else {
            settle()
            return
        }

        self.origin = origin
        let flies = takeWords(from: origin)
        if flies {
            withAnimation(Self.flightBack) {
                liftProgress = 0
            }
        }
        withAnimation(.easeIn(duration: 0.08)) {
            showsContent = false
        }
        withAnimation(.easeIn(duration: 0.12).delay(0.08)) {
            showsOrigin = true
        }
        withAnimation(Self.closing.delay(flies ? 0.11 : 0), completionCriteria: .logicallyComplete) {
            outline = Self.outline(of: origin)
        } completion: {
            model.finish(card.id)
        }
    }

    private func land() {
        guard !reducesMotion else {
            model.release()
            fade()
            return
        }

        settle()
    }

    /// Into the row above the field: the card draws in to a bar with nothing on it, over a row that keeps
    /// still. Only when the bar is there do the row's words change, in place, as the composer takes the light.
    private func settle() {
        origin = nil
        // Saved on their way, the words go with the rest of the card.
        lift   = nil
        withAnimation(.easeIn(duration: 0.07)) {
            showsContent = false
        }
        withAnimation(Self.landing) {
            outline = QuoteOutline(row, radius: Self.rowRadius)
        }
        Task {
            try? await Task.sleep(for: .seconds(0.13))
            guard model.card?.id == card.id else { return }

            model.makeRoom()
            try? await Task.sleep(for: .seconds(0.09))
            guard model.card?.id == card.id else { return }

            model.land()
            withAnimation(.easeOut(duration: 0.14)) {
                hasEdge = false
            }
            // Inside the composer's own outline by then, so nothing shows as it goes.
            try? await Task.sleep(for: .seconds(0.2))
            model.finish(card.id)
        }
    }

    private func fade() {
        withAnimation(Self.reduced, completionCriteria: .logicallyComplete) {
            isVisible = false
        } completion: {
            model.finish(card.id)
        }
    }
}
#endif
