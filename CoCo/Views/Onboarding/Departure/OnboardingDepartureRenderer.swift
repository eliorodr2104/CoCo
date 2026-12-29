#if os(macOS)
import AppKit
import Metal
import QuartzCore
import Synchronization

/// Draws `OnboardingDeparture` into a layer on a thread of its own, so the workspace being built on the
/// main one cannot hold back a frame. It draws only while it runs.
nonisolated final class OnboardingDepartureRenderer: NSObject, CAMetalDisplayLinkDelegate, @unchecked Sendable {

    private struct State {

        var departure : OnboardingDeparture
        var after     : OnboardingDeparturePicture?
        var start     : CFTimeInterval?
        /// When the first frame was shown. `start` moves on with every wait, this does not.
        var origin    : CFTimeInterval?
        /// Whether `departure` knows where the composer is.
        var isAimed   = false
        var isStopped = false
        var onFirstFrame: (@Sendable () -> Void)?

        /// Where time stops while there is nowhere to go on to: the line does not gather before it is known
        /// over what, nor does the screen turn into a workspace nobody has seen.
        var limit: TimeInterval {
            guard isAimed else { return OnboardingDeparture.gathering.lowerBound }
            return after == nil ? OnboardingDeparture.turning.lowerBound : OnboardingDeparture.duration
        }

        /// Lets time go on from where it stopped, if it had.
        mutating func resume(_ change: (inout State) -> Void) {
            let now    = CACurrentMediaTime()
            let before = limit
            change(&self)
            if let start, now - start > before, before < limit {
                self.start = now - before
            }
        }
    }

    static let device = MTLCreateSystemDefaultDevice()
    static let queue  = device?.makeCommandQueue()
    /// Takes a moment to build the first time, so not on the main thread.
    private static let pipeline: (any MTLRenderPipelineState)? = {
        guard let library = device?.makeDefaultLibrary() else { return nil }
        let layout = MTLRenderPipelineDescriptor()
        layout.vertexFunction   = library.makeFunction(name: "onboardingDepartureVertex")
        layout.fragmentFunction = library.makeFunction(name: "onboardingDepartureFragment")
        layout.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try? device?.makeRenderPipelineState(descriptor: layout)
    }()

    private let before: OnboardingDeparturePicture
    private let tone  : SIMD4<Float>
    /// What the main thread and the drawing one both touch. The rest is only ever read.
    private let state : Mutex<State>

    init(
        departure   : OnboardingDeparture,
        before      : OnboardingDeparturePicture,
        tone        : SIMD4<Float>,
        onFirstFrame: @escaping @Sendable () -> Void
    ) {
        self.before = before
        self.tone   = tone
        self.state  = Mutex(State(departure: departure, onFirstFrame: onFirstFrame))
    }

    @concurrent
    static func isAvailable() async -> Bool {
        pipeline != nil && queue != nil
    }

    // MARK: Running

    func run(in layer: CAMetalLayer) {
        let thread = Thread(target: self, selector: #selector(loop(in:)), object: layer)
        thread.qualityOfService = .userInteractive
        thread.name = "coco.onboarding.departure"
        thread.start()
    }

    @objc
    private func loop(in layer: CAMetalLayer) {
        let link = CAMetalDisplayLink(metalLayer: layer)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.delegate = self
        link.add(to: .current, forMode: .default)
        // Ends with the link, the only thing the loop waits for.
        while RunLoop.current.run(mode: .default, before: .distantFuture) {}
    }

    /// The link is let go of on its own thread, with the next frame.
    func stop() {
        state.withLock { $0.isStopped = true }
    }

    /// Says where everything is, as soon as the workspace is laid out.
    func aim(at departure: OnboardingDeparture) {
        state.withLock { state in
            state.resume {
                $0.departure = departure
                $0.isAimed   = true
            }
        }
    }

    /// Puts the workspace behind the blur, or a newer picture of it. Returns when the run ends.
    @discardableResult
    func show(
        _ picture    : OnboardingDeparturePicture,
        for departure: OnboardingDeparture
    ) -> CFTimeInterval {
        aim(at: departure)
        return state.withLock { state in
            state.resume { $0.after = picture }
            return (state.start ?? CACurrentMediaTime()) + OnboardingDeparture.duration
        }
    }

    func metalDisplayLink(
        _ link           : CAMetalDisplayLink,
        needsUpdate update: CAMetalDisplayLink.Update
    ) {
        let shown = update.targetPresentationTimestamp
        let next: (OnboardingDepartureFrame, OnboardingDeparturePicture?, (@Sendable () -> Void)?)? = state.withLock { state in
            guard !state.isStopped else { return nil }
            let start   = state.start ?? shown
            let origin  = state.origin ?? shown
            state.start  = start
            state.origin = origin
            let time    = min(shown - start, state.limit)
            let frame   = state.departure.frame(at: time, waited: shown - origin - time)
            defer { state.onFirstFrame = nil }
            return (frame, state.after, state.onFirstFrame)
        }
        guard let (frame, after, onFirstFrame) = next else {
            link.invalidate()
            return
        }
        guard let commands = Self.queue?.makeCommandBuffer() else { return }
        draw(frame, after: after, into: update.drawable.texture, with: commands)
        if let onFirstFrame {
            commands.addCompletedHandler { _ in onFirstFrame() }
        }
        commands.present(update.drawable)
        commands.commit()
    }

    // MARK: Drawing

    func draw(
        _ frame      : OnboardingDepartureFrame,
        after        : OnboardingDeparturePicture?,
        into texture : any MTLTexture,
        with commands: any MTLCommandBuffer
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture     = texture
        pass.colorAttachments[0].loadAction  = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let pipeline = Self.pipeline,
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var frame  = frame
        frame.tone = tone
        let after  = after ?? before
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<OnboardingDepartureFrame>.stride, index: 0)
        for (index, texture) in [before.sharp, before.blurred, after.sharp, after.blurred].enumerated() {
            encoder.setFragmentTexture(texture, index: index)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}
#endif
