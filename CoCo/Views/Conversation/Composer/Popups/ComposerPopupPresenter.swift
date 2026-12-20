#if os(macOS)
import AppKit
import SwiftUI

/// ComposerPopupPresenter displays a popup floating above the composer inside a shared
/// `ComposerGlassContainer`, so the popup rises out of the composer glass as a drop and falls
/// back into it when closed.
///
/// The popup dismisses on outside clicks within the composer's window and optionally on Escape
/// when the hosted text field does not intercept Escape first.
struct ComposerPopupPresenter<Popup: View>: ViewModifier {

    /// Placement selects horizontal alignment and which click region keeps the popup open.
    enum Placement {

        case centred(on: CGRect)
        case leading
    }

    static var margin: CGFloat { 16 }

    /// Space between popup and composer. It stays wider than the glass blending distance, so an
    /// open popup floats on its own instead of fusing with the composer.
    static var gap: CGFloat { 18 }


    // Brisk, underdamped springs keep the drop jelly-like: it overshoots as the neck snaps and
    // wobbles while it spreads into the box.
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

    private static var openContentAnimation: Animation {
        .easeOut(duration: 0.1)
            .delay(0.03)
    }

    // On close the box gathers into a circle, which the composer then pulls back in.
    private static var gatherAnimation: Animation {
        .spring(
            response       : 0.14,
            dampingFraction: 0.9
        )
    }

    private static var fallAnimation: Animation {
        .spring(
            response       : 0.16,
            dampingFraction: 0.95
        )
    }

    /// Points the composer's glass spreads when it swallows the drop.
    private static var swellDepth: CGFloat { 8 }

    // The swell starts as the falling drop reaches the composer, then springs back with a little
    // rebound: half a bounce.
    private static var swellAnimation: Animation {
        .easeOut(duration: 0.07)
            .delay(0.05)
    }

    private static var settleAnimation: Animation {
        .bouncy(
            duration   : 0.34,
            extraBounce: 0.2
        )
    }

    private static var closeContentAnimation: Animation {
        .easeIn(duration: 0.07)
    }

    @Binding
    var isPresented: Bool

    let placement     : Placement
    let width         : CGFloat
    let cornerRadius  : CGFloat
    let closesOnEscape: Bool
    let onClose       : () -> Void
    let popup         : (CGSize) -> Popup

    @State
    private var composerFrame: CGRect = .zero

    @State
    private var popupFrame: CGRect = .zero

    /// The composer box's glass, which can sit below the top of the composer view behind its
    /// strips and padding. The drop leaves and re-enters through this glass.
    @State
    private var boxFrame: CGRect = .zero

    @State
    private var topContentInset: CGFloat = 0

    @State
    private var isMounted: Bool = false

    /// The drop's progress out of the composer: 0 inside it, 1 detached above it.
    @State
    private var rise: CGFloat = 0

    @State
    private var isOpen: Bool = false

    /// How far the composer's glass currently bulges as it swallows the drop.
    @State
    private var swell: CGFloat = 0

    @State
    private var isContentVisible: Bool = false

    @State
    private var lockedCentre: CGFloat?

    @State
    private var eventMonitor: Any?

    @State
    private var windowMarker: NSView = NSView()

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.composerSwell)
    private var parentSwell

    @Environment(\.composerBoxParts)
    private var parentReportPart

    /// Distance from the popup's bottom edge down to the top of the composer glass.
    private var glassGap: CGFloat {
        guard !boxFrame.isEmpty else { return Self.gap }

        return Self.gap + max(boxFrame.minY - composerFrame.minY, 0)
    }

    private var availableWidth: CGFloat {
        guard composerFrame.width > 0 else { return width }

        return max(
            composerFrame.width - Self.margin * 2,
            0
        )
    }

    private var availableHeight: CGFloat {
        guard composerFrame.minY > 0 else { return .infinity }

        return max(
            composerFrame.minY - topContentInset - Self.margin - Self.gap,
            0
        )
    }

    private var availableSize: CGSize {
        CGSize(
            width : availableWidth,
            height: availableHeight
        )
    }

    private var effectiveWidth: CGFloat {
        min(
            width,
            availableWidth
        )
    }

    private var leadingOffset: CGFloat {
        let renderedWidth = effectiveWidth
        let ideal: CGFloat = switch placement {
            case .centred(let anchor):
                (lockedCentre ?? anchor.midX - composerFrame.minX) - renderedWidth / 2
            case .leading:
                Self.margin
        }
        return min(
            max(
                ideal,
                Self.margin
            ),
            max(
                composerFrame.width - Self.margin - renderedWidth,
                Self.margin
            )
        )
    }


    private var protectedFrame: CGRect {
        switch placement {
            case .centred(let anchor):
                anchor
            case .leading:
                composerFrame
        }
    }

    func body(content: Content) -> some View {
        ComposerGlassContainer {
            ZStack(alignment: .topLeading) {
                popupLayer
                    .zIndex(0)

                content
                    // Only the composer's glass grows, so its text and AppKit views stay put.
                    // Combine with any enclosing popup's swell so nested popups don't mask it.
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
                        refreshTopContentInset()
                    }
                    .background(WindowMarker(view: windowMarker))
                    .zIndex(1)
            }
        }
        .onChange(of: isPresented) {
            if isPresented {
                refreshTopContentInset()
                if case .centred(let anchor) = placement {
                    lockedCentre = anchor.midX - composerFrame.minX
                }
                // A fresh popup expands from its own `onAppear`, once its drop has been laid out.
                if isMounted || reducesMotion {
                    expand()
                }
                isMounted = true
                startMonitoringOutsideEvents()
            } else {
                collapse()
                stopMonitoringOutsideEvents()
                onClose()
            }
        }
        .onAppear {
            refreshTopContentInset()
            if isPresented {
                isMounted        = true
                rise             = 1
                isOpen           = true
                isContentVisible = true
                startMonitoringOutsideEvents()
            }
        }
        .onDisappear {
            stopMonitoringOutsideEvents()
            isContentVisible = false
            rise             = 0
            isOpen           = false
            isMounted        = false
            if isPresented {
                isPresented = false
                onClose()
            }
        }
    }

    private var popupLayer: some View {
        ZStack(alignment: .bottomLeading) {
            if isMounted {
                popup(availableSize)
                    .opacity(isContentVisible ? 1 : 0)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        popupFrame = frame
                    }
                    .modifier(
                        ComposerDroplet(
                            rise        : rise,
                            isOpen      : isOpen,
                            cornerRadius: cornerRadius,
                            gap         : glassGap,
                            // Anchor just inside the composer's top rim so the drop merges and
                            // dissolves right at the edge instead of sliding behind the glass.
                            sinkDepth   : glassGap + 2,
                            tint        : ComposerBox.glassTint(theme)
                        )
                    )
                    .transition(.identity)
                    .onAppear {
                        expand()
                    }
            }
        }
        .padding(
            .bottom,
            Self.gap
        )
        .offset(x: leadingOffset)
        // Zero layout footprint prevents the popup from pinning the composer's width during
        // split-view or window resizes.
        .frame(
            width    : 0,
            height   : 0,
            alignment: .bottomLeading
        )
    }

    /// Pulls a jelly drop out of the composer until its neck snaps, then spreads the detached
    /// circle into the popup box and fades the content in.
    private func expand() {
        guard !reducesMotion else {
            rise             = 1
            isOpen           = true
            isContentVisible = true
            return
        }
        guard rise < 1 else {
            spread()
            return
        }

        withAnimation(
            Self.riseAnimation,
            completionCriteria: .logicallyComplete
        ) {
            rise = 1
        } completion: {
            guard isPresented, rise == 1, !isOpen else { return }

            spread()
        }
    }

    private func spread() {
        withAnimation(Self.spreadAnimation) {
            isOpen = true
        }
        withAnimation(Self.openContentAnimation) {
            isContentVisible = true
        }
    }

    /// Fades the content out, gathers the box into a circle and lets the composer pull it back
    /// in, its glass swelling and springing back as it swallows the drop, before unmounting the
    /// popup.
    ///
    /// The popup collapses in place rather than through a removal transition: a glass view being
    /// removed leaves the `GlassEffectContainer` at once, so it could never morph back.
    private func collapse() {
        guard !reducesMotion else {
            isContentVisible = false
            rise             = 0
            isOpen           = false
            isMounted        = false
            return
        }

        withAnimation(Self.closeContentAnimation) {
            isContentVisible = false
        }
        withAnimation(
            Self.gatherAnimation,
            completionCriteria: .logicallyComplete
        ) {
            isOpen = false
        } completion: {
            // Reopening during the collapse spreads the circle again from `expand()`.
            guard !isPresented, !isOpen else { return }

            withAnimation(Self.fallAnimation) {
                rise = 0
            } completion: {
                guard !isPresented, rise == 0 else { return }

                isMounted = false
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

    private func refreshTopContentInset() {
        guard let window = windowMarker.window,
              let contentHeight = window.contentView?.bounds.height else {
            topContentInset = 0
            return
        }
        topContentInset = max(
            contentHeight - window.contentLayoutRect.maxY,
            0
        )
    }

    private func startMonitoringOutsideEvents() {
        guard eventMonitor == nil else { return }

        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { event in
            if event.type == .keyDown {
                guard closesOnEscape, event.keyCode == 53 else { return event }

                isPresented = false
                return nil
            }

            guard let window = windowMarker.window,
                  event.window === window,
                  let contentHeight = window.contentView?.bounds.height else {
                return event
            }

            // Convert AppKit bottom-left window coordinates to SwiftUI top-left global space.
            let point = CGPoint(
                x: event.locationInWindow.x,
                y: contentHeight - event.locationInWindow.y
            )
            if !protectedFrame.contains(point), !popupFrame.contains(point) {
                isPresented = false
            }
            return event
        }
    }

    private func stopMonitoringOutsideEvents() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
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

        func sizeThatFits(
            _ proposal: ProposedViewSize,
            nsView    : NSView,
            context   : Context
        ) -> CGSize? {
            .zero
        }
    }
}

extension View {

    /// Presents `popup` anchored above the modified composer view inside a shared
    /// `ComposerGlassContainer`, passing the available size.
    func composerPopup<Popup: View>(
        isPresented       : Binding<Bool>,
        placement         : ComposerPopupPresenter<Popup>.Placement,
        width             : CGFloat,
        cornerRadius      : CGFloat,
        closesOnEscape    : Bool = true,
        onClose           : @escaping () -> Void = {},
        @ViewBuilder popup: @escaping (CGSize) -> Popup
    ) -> some View {
        modifier(
            ComposerPopupPresenter(
                isPresented   : isPresented,
                placement     : placement,
                width         : width,
                cornerRadius  : cornerRadius,
                closesOnEscape: closesOnEscape,
                onClose       : onClose,
                popup         : popup
            )
        )
    }
}
#endif
