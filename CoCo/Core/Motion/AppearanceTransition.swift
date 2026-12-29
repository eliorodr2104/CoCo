#if os(macOS)
import AppKit
import ScreenCaptureKit

/// Switches the app between light and dark, or to another theme, with a circle that opens from the
/// control that asked for it. Every visible window is covered with a picture of itself, the colors
/// change underneath, and one circle, shared by all windows, uncovers the result. For a theme its edge
/// is a wide gradient, in which the old colors turn into the new ones.
@MainActor
final class AppearanceTransition {

    enum Change: Sendable {
        case mode
        case theme
    }

    /// Measured durations of the most recent transition, for latency diagnostics.
    struct Timing: Sendable, Equatable {
        let captureMs      : Double
        let applyMs        : Double
        let settleMs       : Double
        let totalToRevealMs: Double
    }

    private(set) var lastTiming: Timing?

    /// The change goes ahead without its animation if the windows cannot be pictured by then.
    private static let captureTimeout = Duration.milliseconds(300)

    private var covers : [AppearanceTransitionWindow] = []
    private var pending: (() -> Void)?
    private var task   : Task<Void, Never>?

    /// The first picture an app takes is much slower than the next ones, so one is taken in advance
    /// where a switch may follow.
    func prepare() async {
        _ = await Self.pictures(of: Self.visibleWindows.suffix(1))
    }

    /// Runs `change`, which must switch what `subject` says, and animates the result. A switch asked for
    /// while another one is under way ends that one first; if it had not happened yet, it is dropped,
    /// because the new one replaces it.
    func run(
        from origin     : CGPoint,
        changing subject: Change = .mode,
        reducesMotion   : Bool? = nil,
        change          : @escaping () -> Void
    ) {
        let reducesMotion = reducesMotion ?? MotionPreferences.reducesMotion
        task?.cancel()
        removeCovers()
        pending = change

        let timeout = Task {
            try? await Task.sleep(for: Self.captureTimeout)
            if !Task.isCancelled {
                applyPending()
            }
        }
        task = Task {
            await withTaskCancellationHandler {
                await animate(from: origin, changing: subject, reducesMotion: reducesMotion)
            } onCancel: {
                timeout.cancel()
            }
            timeout.cancel()
        }
    }

    private func animate(
        from origin     : CGPoint,
        changing subject: Change,
        reducesMotion   : Bool
    ) async {
        let clock   = ContinuousClock()
        let started = clock.now
        let windows = Self.visibleWindows
        let pictures = await Self.pictures(of: windows)
        let captureEnd = clock.now

        // Superseded, or already changed without waiting for the pictures.
        guard !Task.isCancelled, pending != nil else { return }

        let wasDark = windows.map(\.isDark)
        covers = windows.compactMap { window in
            pictures[window.windowNumber].map { picture in
                AppearanceTransitionWindow(covering: window, picture: picture)
            }
        }
        // The covers have to be on screen before anything changes behind them.
        CATransaction.flush()
        try? await Task.sleep(for: .milliseconds(24))
        guard !Task.isCancelled else { return }

        let application = NSApplication.shared
        let previous    = application.appearance?.name
        let applyStart  = clock.now
        applyPending()
        let applyEnd = clock.now

        // Wait until AppKit/SwiftUI propagate the new appearance to the windows. Nothing tells of a theme.
        for _ in 0..<16 where subject == .mode && windows.map(\.isDark) == wasDark {
            // The app has switched and looks the same, as from Dark to a System that is dark.
            // Nothing is going to change, so the covers do not hold back the new selection.
            if application.appearance?.name != previous,
               wasDark.allSatisfy({ $0 == application.effectiveAppearance.isDark }) {
                break
            }
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
        }
        let settleEnd = clock.now
        lastTiming = Timing(
            captureMs      : Self.milliseconds(from: started, to: captureEnd),
            applyMs        : Self.milliseconds(from: applyStart, to: applyEnd),
            settleMs       : Self.milliseconds(from: applyEnd, to: settleEnd),
            totalToRevealMs: Self.milliseconds(from: started, to: settleEnd)
        )
        guard subject == .theme || windows.map(\.isDark) != wasDark else {
            removeCovers()
            return
        }
        windows.forEach { $0.displayIfNeeded() }
        // Views that take a theme by themselves, as the editor does, draw it a frame or two later.
        try? await Task.sleep(for: .milliseconds(subject == .theme ? 48 : 16))
        guard !Task.isCancelled else { return }

        let radius = Self.radius(
            from    : origin,
            covering: covers.map(\.frame)
        )
        let animated = covers
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            // A newer transition has its own covers.
            guard let self, self.covers == animated else { return }
            self.removeCovers()
        }
        for cover in animated {
            if reducesMotion {
                cover.fadeOut()
            } else {
                switch subject {
                case .mode:  cover.open(from: origin, radius: radius)
                case .theme: cover.dissolve(from: origin, radius: radius)
                }
            }
        }
        CATransaction.commit()
    }

    private func applyPending() {
        let change = pending
        pending = nil
        change?()
    }

    private func removeCovers() {
        covers.forEach { $0.remove() }
        covers = []
    }

    private static func milliseconds(
        from start: ContinuousClock.Instant,
        to end    : ContinuousClock.Instant
    ) -> Double {
        let components = (end - start).components
        return Double(components.seconds) * 1_000 + Double(components.attoseconds) / 1_000_000_000_000_000
    }

    private static var visibleWindows: [NSWindow] {
        NSApplication.shared.windows.filter {
            $0.isVisible && $0.styleMask.contains(.titled) && $0.occlusionState.contains(.visible)
        }
    }

    /// Where a control was clicked, or its middle when it was used with the keyboard, on the screen.
    /// `frame` is the control's in its window.
    static func origin(of frame: CGRect) -> CGPoint {
        let application = NSApplication.shared
        let isClick = switch application.currentEvent?.type {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged: true
        default: false
        }
        guard !isClick, let window = application.keyWindow, let content = window.contentView else {
            return NSEvent.mouseLocation
        }
        let center = CGPoint(
            x: frame.midX,
            y: content.isFlipped ? frame.midY : content.bounds.height - frame.midY
        )
        return window.convertPoint(toScreen: content.convert(center, to: nil))
    }

    /// Distance from `origin` to the farthest corner of any of the frames.
    nonisolated static func radius(
        from origin: CGPoint,
        covering frames: [CGRect]
    ) -> CGFloat {
        frames.map { frame in
            hypot(
                max(abs(frame.minX - origin.x), abs(frame.maxX - origin.x)),
                max(abs(frame.minY - origin.y), abs(frame.maxY - origin.y))
            )
        }
        .max() ?? 0
    }

    /// Exact pictures, materials and shaders included, which AppKit's own view caching leaves out.
    /// An app may capture its own windows this way without the screen recording permission.
    /// Without `children`, what lies over a window, as a cover does, stays out of its picture.
    static func pictures(
        of windows: [NSWindow],
        children  : Bool = true
    ) async -> [Int: CGImage] {
        guard let content = try? await SCShareableContent.currentProcess else { return [:] }

        var pictures: [Int: CGImage] = [:]
        for window in windows {
            guard let source = content.windows.first(where: { Int($0.windowID) == window.windowNumber }) else {
                continue
            }
            let configuration = SCStreamConfiguration()
            configuration.width                      = Int(window.frame.width * window.backingScaleFactor)
            configuration.height                     = Int(window.frame.height * window.backingScaleFactor)
            configuration.captureResolution          = .best
            configuration.ignoreShadowsSingleWindow  = true
            configuration.showsCursor                = false
            configuration.includeChildWindows        = children
            pictures[window.windowNumber] = try? await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: source),
                configuration: configuration
            )
        }
        return pictures
    }
}

private extension NSWindow {

    var isDark: Bool { effectiveAppearance.isDark }
}
#endif
