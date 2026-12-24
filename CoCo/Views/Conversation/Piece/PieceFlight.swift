#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Carries a piece of the chat into the composer: a step that failed, a command, a few lines of code.
///
/// The choreography, whoever starts it:
/// 1. **Press.** Kept pressed, the piece goes out of focus and gives in towards the pointer, with a ring closing on
///    it. Let go before the end it springs back, and nothing happened.
/// 2. **Collapse.** Pressed enough, it falls into that point, off the page, where its place dims.
/// 3. **Wave.** It opens again in the hand and a wave runs out through it, leaving it sharp.
/// 4. **Carry.** It follows the pointer from just above it, a little behind, drawing in to a size that is easy to
///    see past. Over the composer the glass swells and lights up, and a mark between the words says where it goes.
/// 5. **Absorb.** Let go there, it is in the prompt at once, in that place; the picture is only drawn into it, near
///    end first, and the words come as it gets there. The glass closes over it with a ring and gives a little. A
///    failure goes to the shoulder over the field instead.
/// 6. **Return.** Let go anywhere else, it goes back where it came from and nothing happened.
///
/// Nothing depends on the picture getting there, and under Reduce Motion there is none.
@Observable
@MainActor
final class PieceFlight {

    struct Load: Identifiable {

        let id = UUID()
        let quote : MessageQuote
        let image : CGImage
        /// Where it was drawn, in SwiftUI's global space, as everything here.
        let source: CGRect
        /// Of its corners.
        let radius: CGFloat
    }

    private(set) var load: Load?

    @ObservationIgnored
    private var pressed: CGPoint = .zero

    /// Where the pointer has the piece, while it does.
    private(set) var pointer: CGPoint?

    /// Whether letting go now puts it in the composer, which says so.
    @ObservationIgnored
    var isOverComposer = false

    /// The block the picture is on its way to, which waits for it to show its words.
    private(set) var arriving: MessageQuote.ID?

    /// Pieces the glass took in so far, and where the last one went.
    private(set) var landings = 0
    private(set) var landing: CGPoint = .zero

    /// Where each failure over the composer's field is, for a picture on its way to one.
    @ObservationIgnored
    var places: [MessageQuote.ID: CGRect] = [:]

    /// Where a piece is among the words of the field.
    @ObservationIgnored
    var placeInField: (MessageQuote.ID) -> CGRect? = { _ in nil }

    /// All there is to fly over.
    @ObservationIgnored
    var stage = CGRect.infinite

    @ObservationIgnored
    private(set) var motion = PieceMotion(source: .zero)

    /// Puts a piece in the draft, at a point of the composer or where the person is writing. False when it has it
    /// already.
    @ObservationIgnored
    var onTake: (MessageQuote, CGPoint?) -> Bool = { _, _ in false }

    /// Puts what was written about the changes in the draft, each with the lines it is about.
    @ObservationIgnored
    var onTakeNotes: ([DiffNote]) -> Void = { _ in }

    /// Called once the piece is off the page and again when its place there is its own again.
    @ObservationIgnored
    var onLift: (_ isLifted: Bool) -> Void = { _ in }

    // MARK: - Held by the pointer

    /// The end of the press, told once the piece is in the hand.
    @ObservationIgnored
    private var onGrab: (() -> Void)?

    /// Begins to press a piece off the page at `point`. It comes off by itself when it is pressed long enough.
    func press(_ load: Load, at point: CGPoint, onGrab: @escaping () -> Void) {
        guard self.load == nil else { return }

        isOverComposer = false
        self.onGrab    = onGrab
        pressed        = point
        motion         = PieceMotion(source: load.source, press: point)
        motion.push()
        self.load      = load
        onLift(true)
    }

    /// Takes the piece that is being pressed in the hand, now at `point`.
    func grab(at point: CGPoint) {
        guard load != nil, motion.phase == .pressed else { return }

        motion.grab(isCalm: MotionPreferences.reducesMotion)
        pointer = point
        onGrab?()
        onGrab  = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Lets a piece that has not come off spring back.
    func release() {
        guard load != nil, motion.phase == .pressed else { return }

        onGrab = nil
        MotionPreferences.reducesMotion ? finish() : motion.goHome()
    }

    /// Ends the way of a piece that was let go, which keeps nobody from taking the next.
    func settle() {
        if pointer == nil, motion.phase != .pressed { finish() }
    }

    func move(to point: CGPoint) {
        if pointer != nil { pointer = point }
    }

    /// Lets the piece go. True when the message has it now.
    @discardableResult
    func drop() -> Bool {
        guard let load, pointer != nil else { return false }

        // Blank from the start: its words come with the picture.
        let flies   = !MotionPreferences.reducesMotion
        arriving    = isOverComposer && flies ? load.quote.id : nil
        let isTaken = isOverComposer && onTake(load.quote, pointer)
        pointer     = nil
        if !isTaken { arriving = nil }
        if !flies {
            finish()
        } else if isTaken {
            motion.absorb()
        } else {
            motion.goHome()
        }
        return isTaken
    }

    // MARK: - By itself

    /// Sends a piece straight to the composer, as its button does.
    func send(_ load: Load) {
        guard self.load == nil else {
            _ = onTake(load.quote, nil)
            return
        }
        arriving = MotionPreferences.reducesMotion ? nil : load.quote.id
        guard onTake(load.quote, nil), arriving != nil else {
            arriving = nil
            return
        }

        motion    = PieceMotion(source: load.source)
        self.load = load
        onLift(true)
        motion.absorb()
    }

    // MARK: - Told by what draws it

    func step(_ time: Double) {
        motion.step(time, towards: pointer ?? motion.center, within: stage)
        if motion.phase == .pressed, motion.pressure >= 1 { grab(at: pressed) }
        // The glass closes while the last of it is going in.
        if motion.phase == .absorbed, motion.progress > 0.72, let id = arriving {
            landing  = place(of: id).map { CGPoint(x: $0.midX, y: $0.midY) } ?? motion.center
            arriving = nil
            landings += 1
        }
        if motion.phase == .done { finish() }
    }

    /// Where the piece is going.
    var target: CGRect {
        load.flatMap { place(of: $0.quote.id) } ?? motion.source
    }

    private func place(of id: MessageQuote.ID) -> CGRect? {
        places[id].flatMap { $0.width > 0 ? $0 : nil } ?? placeInField(id)
    }

    private func finish() {
        guard load != nil else { return }

        load     = nil
        pointer  = nil
        arriving = nil
        onLift(false)
    }
}
#endif
