#if os(macOS)
import AppKit
import SwiftUI

/// Takes the app from the last onboarding screen to its workspace. The screen is pictured, the real
/// workspace takes its place behind the picture and is pictured in turn, and one picture becomes the
/// other (`OnboardingDeparture`). The last frame is the workspace as it is, so nothing is left to do
/// but take the picture away.
@MainActor
final class OnboardingDepartureTransition {

    /// The app goes on without a window's picture if it is not there by then.
    private static let captureTimeout = Duration.milliseconds(300)

    let marks = OnboardingDepartureMarks()

    /// The first picture, blur and pipeline an app asks for take much longer than the next ones, so they
    /// are asked for while there is still something to choose.
    func prepare() async {
        guard let window = marks.window.window, let queue = OnboardingDepartureRenderer.queue,
              let picture = await Self.picture(of: window) else { return }
        _ = await OnboardingDeparturePicture.make(of: picture, scale: window.backingScaleFactor, on: queue)
        _ = await OnboardingDepartureRenderer.isAvailable()
    }

    /// Runs `change`, which must put the workspace in the place of onboarding, once it is out of sight.
    func run(change: @escaping () -> Void) {
        Task {
            let isCalm = MotionPreferences.reducesMotion || MotionPreferences.reducesTransparency
            async let isAvailable = OnboardingDepartureRenderer.isAvailable()
            guard let window = marks.window.window, let picture = await Self.picture(of: window) else {
                change()
                return
            }
            let cover = OnboardingDepartureWindow(covering: window, picture: picture)
            marks.isCovering = true
            cover.onEnd = { [marks] in marks.isCovering = false }
            guard !isCalm, await isAvailable,
                  await play(on: cover, over: window, picture: picture, change: change) else {
                await fade(cover, change: change)
                return
            }
        }
    }

    /// Whether it got to play; if not, the cover is still there and only has to go.
    private func play(
        on cover   : OnboardingDepartureWindow,
        over window: NSWindow,
        picture    : CGImage,
        change     : () -> Void
    ) async -> Bool {
        let scale  = window.backingScaleFactor
        let isDark = window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        guard let queue = OnboardingDepartureRenderer.queue,
              let before = await OnboardingDeparturePicture.make(of: picture, scale: scale, on: queue) else { return false }
        cover.round(to: before.corner)

        // Nobody knows where the composer is before the workspace is laid out: until then, a guess that only
        // the line is drawn by.
        func departure() -> OnboardingDeparture {
            let size     = window.frame.size
            let composer = OnboardingDepartureMarks.frame(of: marks.composer)
                ?? CGRect(x: size.width / 2 - 300, y: size.height - 120, width: 600, height: 100)
            return OnboardingDeparture(
                size    : size,
                composer: composer,
                welcome : OnboardingDepartureMarks.frame(of: marks.welcome),
                scale   : scale,
                isDark  : isDark
            )
        }

        var renderer: OnboardingDepartureRenderer?
        defer { renderer?.stop() }
        let isDrawing: Bool? = await Self.answer(within: Self.captureTimeout) { answer in
            let first = OnboardingDepartureRenderer(
                departure: departure(),
                before   : before,
                tone     : Self.tone(in: window)
            ) {
                Task { @MainActor in answer(true) }
            }
            first.run(in: cover.light)
            renderer = first
        }
        guard isDrawing != nil, let renderer else { return false }

        // The first frame is on its way to the screen. Now the workspace can be built behind it, what the drop has to
        // know first and the rest while it gathers.
        try? await Task.sleep(for: .milliseconds(24))
        marks.stage = .composer
        Self.withoutAnimation(change)
        await Self.settle(window)
        renderer.aim(at: departure())
        for stage in [OnboardingDepartureMarks.Stage.sidebar, .home] {
            Self.withoutAnimation { marks.stage = stage }
            await Self.settle(window)
        }
        guard !cover.isCutShort, let after = await Self.workspace(of: window, scale: scale, on: queue),
              !cover.isCutShort, window.frame.size == cover.frame.size else { return false }
        // The workspace has a toolbar, which can make its window rounder.
        cover.round(to: after.corner)
        cover.play()
        var end = renderer.show(after, for: departure())

        // What is still loading as the workspace appears has until its composer clears up. A newer picture
        // before that cannot be told from this one, out of focus as they are.
        let rest = OnboardingDeparture.duration - OnboardingDeparture.clearing.lowerBound + 0.2
        try? await Task.sleep(for: .seconds(max(end - CACurrentMediaTime() - rest, 0)))
        if !cover.isCutShort, let latest = await Self.workspace(of: window, scale: scale, on: queue) {
            end = renderer.show(latest, for: departure())
        }
        try? await Task.sleep(for: .seconds(max(end - CACurrentMediaTime(), 0)))
        if !cover.isCutShort {
            cover.remove()
        }
        // Its own fade needs the picture for a little longer.
        try? await Task.sleep(for: .milliseconds(200))
        return true
    }

    private func fade(_ cover: OnboardingDepartureWindow, change: () -> Void) async {
        // The cover has to be on screen before anything changes behind it.
        CATransaction.flush()
        try? await Task.sleep(for: .milliseconds(24))
        // Again if it had already been put there, which changes nothing.
        Self.withoutAnimation(change)
        try? await Task.sleep(for: .milliseconds(32))
        cover.leave()
    }

    /// Gives what was just built the two passes it takes to find its place.
    private static func settle(_ window: NSWindow) async {
        for _ in 0..<2 {
            try? await Task.sleep(for: .milliseconds(16))
            window.displayIfNeeded()
        }
    }

    private static func withoutAnimation(_ change: () -> Void) {
        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly, change)
    }

    /// The light of onboarding, as it comes out in this window.
    private static func tone(in window: NSWindow) -> SIMD4<Float> {
        var tone = SIMD4<Float>(1, 1, 1, 1)
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            if let color = NSColor(named: "OnboardingLight")?.usingColorSpace(.sRGB) {
                tone = SIMD4(Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent), 1)
            }
        }
        return tone
    }

    private static func workspace(
        of window: NSWindow,
        scale    : CGFloat,
        on queue : any MTLCommandQueue
    ) async -> OnboardingDeparturePicture? {
        guard let picture = await picture(of: window, children: false) else { return nil }
        return await OnboardingDeparturePicture.make(of: picture, scale: scale, on: queue)
    }

    private static func picture(
        of window: NSWindow,
        children : Bool = true
    ) async -> CGImage? {
        await answer(within: captureTimeout) { answer in
            Task {
                if let picture = await AppearanceTransition.pictures(of: [window], children: children)[window.windowNumber] {
                    answer(picture)
                }
            }
        }
    }

    /// What `ask` is answered with, or nothing if it takes too long. Later answers are ignored.
    private static func answer<Answer>(
        within timeout: Duration,
        to ask        : (@escaping @MainActor (Answer) -> Void) -> Void
    ) async -> Answer? {
        await withCheckedContinuation { continuation in
            var waiting: CheckedContinuation<Answer?, Never>? = continuation
            let resume: @MainActor (Answer?) -> Void = { answer in
                waiting?.resume(returning: answer)
                waiting = nil
            }
            ask { resume($0) }
            Task {
                try? await Task.sleep(for: timeout)
                resume(nil)
            }
        }
    }
}
#endif
