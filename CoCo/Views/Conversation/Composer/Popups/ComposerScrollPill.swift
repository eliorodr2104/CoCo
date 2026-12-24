#if os(macOS)
import SwiftUI

/// ComposerScrollPill presents the transcript's scroll-to-end capsule inside the composer's
/// `ComposerGlassContainer`, emerging from and sinking back into the composer glass as a
/// `ComposerDroplet`. It is the only thing that ever leaves the composer: panels stay part of it.
struct ComposerScrollPill: ViewModifier {

    static var pillHeight: CGFloat { 32 }
    static var gap       : CGFloat { 12 }
    static var dropSide  : CGFloat { 28 }
    static var detachLift: CGFloat { 18 }
    static var swellDepth: CGFloat { 5 }

    private static var riseAnimation: Animation {
        .spring(
            response       : 0.17,
            dampingFraction: 0.58
        )
    }

    private static var spreadAnimation: Animation {
        .spring(
            response       : 0.19,
            dampingFraction: 0.72
        )
    }

    /// When the drop is about 70% of its way up `riseAnimation`, and starts to open.
    private static let opening = 0.05

    /// All there is under Reduce Motion.
    private static var fadeAnimation: Animation {
        .easeOut(duration: 0.15)
    }

    private static var openContentAnimation: Animation {
        .easeOut(duration: 0.1)
            .delay(0.03)
    }

    private static var gatherAnimation: Animation {
        .spring(
            response       : 0.14,
            dampingFraction: 0.9
        )
    }

    private static var fallAnimation: Animation {
        .spring(
            response       : 0.22,
            dampingFraction: 0.92
        )
    }

    private static var swellAnimation: Animation {
        .easeOut(duration: 0.07)
            .delay(0.05)
    }

    private static var settleAnimation: Animation {
        .bouncy(
            duration   : 0.3,
            extraBounce: 0.2
        )
    }

    private static var closeContentAnimation: Animation {
        .easeIn(duration: 0.07)
    }

    let pill       : TranscriptController.ScrollPill?
    let isSuppressed: Bool
    /// How far the strips are out of the composer's box, over which the pill stands.
    let shoulder   : CGFloat
    let onTap      : () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.composerSwell)
    private var parentSwell

    @Environment(\.composerBoxParts)
    private var parentReportPart

    @State
    private var composerFrame: CGRect = .zero

    @State
    private var boxFrame: CGRect = .zero

    @State
    private var displayed: TranscriptController.ScrollPill?

    @State
    private var isMounted: Bool = false

    @State
    private var rise: CGFloat = 0

    @State
    private var isOpen: Bool = false

    @State
    private var isContentVisible: Bool = false

    @State
    private var swell: CGFloat = 0

    @State
    private var accentAmount: Double = 0

    private var isTargetVisible: Bool {
        pill != nil && !isSuppressed
    }

    private var glassGap: CGFloat {
        guard !boxFrame.isEmpty else { return Self.gap }

        return Self.gap + room
    }

    /// The room of the strips, which the layout gives them before they are there.
    private var room: CGFloat {
        boxFrame.isEmpty ? 0 : max(boxFrame.minY - composerFrame.minY, 0)
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .top) {
            pillLayer
                .offset(y: room)
                .offset(y: -shoulder)
                .zIndex(0)

            content
                .environment(
                    \.composerSwell,
                    max(parentSwell, swell)
                )
                .environment(
                    \.composerBoxParts,
                    ComposerBox.PartsReport { part, frame in
                        if part == .box {
                            boxFrame = frame
                        }
                        parentReportPart?(part, frame)
                    }
                )
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .global)
                } action: { frame in
                    composerFrame = frame
                }
                .zIndex(1)
        }
        .onChange(of: pill) {
            if let pill {
                let targetAccent: Double = pill.isAccent ? 1 : 0
                if !isMounted || reducesMotion {
                    displayed    = pill
                    accentAmount = targetAccent
                } else {
                    withAnimation(
                        .spring(
                            response       : 0.28,
                            dampingFraction: 0.86
                        )
                    ) {
                        displayed = pill
                    }
                    withAnimation(.easeInOut(duration: 0.32)) {
                        accentAmount = targetAccent
                    }
                }
            }
            syncVisibility()
        }
        .onChange(of: isSuppressed) {
            syncVisibility()
        }
        .onAppear {
            if let pill, !isSuppressed {
                displayed        = pill
                accentAmount     = pill.isAccent ? 1 : 0
                isMounted        = true
                rise             = 1
                isOpen           = true
                isContentVisible = true
            }
        }
    }

    private var pillLayer: some View {
        ZStack(alignment: .bottom) {
            if isMounted, let displayed {
                button(for: displayed)
                    .modifier(
                        ArrivalSheen(
                            arrivals    : displayed.newMessages,
                            cornerRadius: Self.pillHeight / 2,
                            isOnAccent  : displayed.isAccent
                        )
                    )
                    .transition(reducesMotion ? .opacity : .identity)
                    .accessibilityLabel(
                        displayed.title == "Scroll to end"
                            ? displayed.title
                            : "\(displayed.title). Jump to latest message"
                    )
                    .onAppear {
                        expand()
                    }
            }
        }
        .padding(
            .bottom,
            Self.gap
        )
        // Zero layout footprint keeps the composer's size unchanged during resizes.
        .frame(
            width    : 0,
            height   : 0,
            alignment: .bottom
        )
    }

    @ViewBuilder
    private func button(for displayed: TranscriptController.ScrollPill) -> some View {
        // Blend continuously from the composer's glass tint to accent so the pill
        // matches the composer at rest and transitions smoothly on new messages.
        let tint = ComposerBox.glassTint(theme).mix(
            with: Color(theme.accentColorName),
            by  : accentAmount
        )
        if reducesMotion {
            // Glass does not follow an opacity around it: it comes and goes by its own transition.
            label(for: displayed)
                .liquidGlassSurface(in: Capsule(), tint: tint)
                .glassEffectTransition(.materialize)
        } else {
            label(for: displayed)
                .modifier(
                    ComposerDroplet(
                        rise        : rise,
                        isOpen      : isOpen,
                        cornerRadius: Self.pillHeight / 2,
                        gap         : glassGap,
                        // Anchor just inside the composer's top rim so the drop merges and
                        // dissolves right at the edge instead of sliding behind the glass.
                        sinkDepth   : glassGap + 2,
                        dropSide    : Self.dropSide,
                        detachLift  : Self.detachLift,
                        tint        : tint
                    )
                )
        }
    }

    private func label(for displayed: TranscriptController.ScrollPill) -> some View {
        Button(action: onTap) {
            let foregroundColor: Color = displayed.isAccent
                ? theme.accentLabelColor(in: colorScheme, isActive: appearsActive)
                : .primary

            HStack(spacing: 6) {
                Image(systemName: "arrow.down")
                    .font(
                        .system(
                            size  : 12,
                            weight: .semibold
                        )
                    )

                MetalBlurText(
                    displayed.title,
                    font     : .systemFont(ofSize: 13, weight: .medium),
                    textColor: foregroundColor
                )
            }
            .foregroundStyle(foregroundColor)
            .padding(
                .horizontal,
                14
            )
            .frame(height: Self.pillHeight)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .opacity(isContentVisible ? 1 : 0)
    }

    private func syncVisibility() {
        if isTargetVisible {
            if isMounted {
                expand()
            } else {
                rise             = reducesMotion ? 1 : 0
                isOpen           = reducesMotion
                isContentVisible = reducesMotion
            }
            withAnimation(reducesMotion ? Self.fadeAnimation : nil) {
                isMounted = true
            }
        } else {
            collapse()
        }
    }

    private func expand() {
        let targetAccent: Double = displayed?.isAccent == true ? 1 : 0
        guard !reducesMotion else {
            rise             = 1
            isOpen           = true
            isContentVisible = true
            accentAmount     = targetAccent
            return
        }
        withAnimation(.easeInOut(duration: 0.22)) {
            accentAmount = targetAccent
        }
        guard rise < 1 else {
            spread()
            return
        }

        withAnimation(Self.riseAnimation) {
            rise = 1
        }
        // On its way up still, so that rising and opening are one movement.
        spread(after: Self.opening)
    }

    private func spread(after delay: Double = 0) {
        withAnimation(Self.spreadAnimation.delay(delay)) {
            isOpen = true
        }
        withAnimation(Self.openContentAnimation.delay(delay)) {
            isContentVisible = true
        }
    }

    private func collapse() {
        guard isMounted else { return }
        guard !reducesMotion else {
            withAnimation(Self.fadeAnimation) {
                isMounted = false
            }
            return
        }

        withAnimation(Self.closeContentAnimation) {
            isContentVisible = false
        }
        // Start softening the accent tint while gathering so the drop blends into the composer's
        // neutral glass instead of reading as a blue disc passing behind it.
        withAnimation(.easeInOut(duration: 0.2)) {
            accentAmount = 0
        }
        withAnimation(
            Self.gatherAnimation,
            completionCriteria: .logicallyComplete
        ) {
            isOpen = false
        } completion: {
            guard !isTargetVisible, !isOpen else { return }

            withAnimation(Self.fallAnimation) {
                rise = 0
            } completion: {
                guard !isTargetVisible, rise == 0 else { return }

                isMounted    = false
                displayed    = nil
                accentAmount = 0
            }
            withAnimation(Self.swellAnimation) {
                swell = Self.swellDepth
            } completion: {
                withAnimation(Self.settleAnimation) {
                    swell = 0
                }
            }
        }
    }
}

extension View {

    /// Presents the transcript's scroll-to-end capsule emerging as a Liquid Glass drop above the
    /// composer box inside its enclosing `ComposerGlassContainer`.
    func composerScrollPill(
        pill        : TranscriptController.ScrollPill?,
        isSuppressed: Bool = false,
        shoulder    : CGFloat = 0,
        onTap       : @escaping () -> Void
    ) -> some View {
        modifier(
            ComposerScrollPill(
                pill        : pill,
                isSuppressed: isSuppressed,
                shoulder    : shoulder,
                onTap       : onTap
            )
        )
    }
}
#endif
