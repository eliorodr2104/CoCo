import CoreGraphics
import Foundation

/// Where a piece that is taken out of the chat is, step by step, and what happens to it on the way.
///
/// Pressed, it goes out of focus and gives in towards the finger; pressed enough, it falls into that point and
/// opens again in the hand, with a wave running out through it as it comes back into focus. Held, it follows the
/// pointer on a spring; let go, it is drawn into its place or goes back where it came from.
///
/// Only numbers, so the choreography can be read and tested apart from what draws it.
nonisolated struct PieceMotion: Sendable, Equatable {

    enum Phase: Sendable, Equatable {
        case pressed
        case held
        case absorbed
        case returning
        case done
    }

    /// How long it has to be pressed to come off.
    static let hold      : Double = 0.4
    /// How long it takes to fall into the point it was pressed at, to be in focus again, and for the wave to pass.
    static let collapse  : Double = 0.13
    static let refocus   : Double = 0.3
    static let rippling  : Double = 0.75
    /// How long the glass takes to draw a piece in, and a piece to go home.
    static let absorption: Double = 0.46
    static let homecoming: Double = 0.3
    /// The widest and tallest a piece is while it is carried.
    static let carried = CGSize(width: 260, height: 92)
    /// Room between it and the pointer.
    static let clearance: CGFloat = 16

    private(set) var phase = Phase.held
    /// The middle of the piece and how fast it moves, in points and points per second.
    private(set) var center  : CGPoint
    private(set) var velocity = CGVector.zero
    private(set) var size    : CGSize
    /// How far off the page it is, from 0 to 1.
    private(set) var lift = 0.0
    /// How much of the absorption, or of the way home, is behind it.
    private(set) var progress = 0.0
    /// How hard it is pressed, from 0 to 1, where it comes off.
    private(set) var pressure = 0.0
    /// How large it is of its own size: next to nothing as it falls in, a little over one as it opens.
    private(set) var swell = 1.0
    private var swelling = 0.0
    /// Seconds in the hand since it was pressed off; nil for one that was not.
    private var age: Double?

    let source: CGRect
    /// Where it was pressed, from 0 to 1 across and down it.
    let press : CGPoint

    init(
        source  : CGRect,
        press   : CGPoint? = nil
    ) {
        self.source = source
        self.press  = press.map { point in
            CGPoint(x: (point.x - source.minX) / max(source.width, 1), y: (point.y - source.minY) / max(source.height, 1))
        } ?? CGPoint(x: 0.5, y: 0.5)
        center = CGPoint(x: source.midX, y: source.midY)
        size   = source.size
    }

    var frame: CGRect {
        let shown = CGSize(width: size.width * swell, height: size.height * swell)
        return CGRect(x: center.x - shown.width / 2, y: center.y - shown.height / 2, width: shown.width, height: shown.height)
    }

    /// How far out of focus it is.
    var blur: Double {
        guard phase == .held, let age else { return pressure }

        return age < Self.collapse ? 1 : max(0, 1 - (age - Self.collapse) / Self.refocus)
    }

    /// How far the wave has run, from 0 to 1.
    var wave: Double {
        age.map { min(max(($0 - Self.collapse) / Self.rippling, 0), 1) } ?? 1
    }

    private var carriedSize: CGSize {
        let scale = min(1, Self.carried.width / max(source.width, 1), Self.carried.height / max(source.height, 1))
        // Not so small that it cannot be read on its way.
        let kept  = max(scale, 0.42)
        return CGSize(width: source.width * kept, height: source.height * kept)
    }

    mutating func push() {
        phase = .pressed
    }

    /// Takes it in the hand. Pressed off, it falls in first, unless it is to stay `calm`.
    mutating func grab(isCalm: Bool = false) {
        guard phase == .pressed else { return }

        phase = .held
        age   = isCalm ? nil : 0
        if isCalm { pressure = 0 }
    }

    mutating func absorb() {
        guard phase == .held else { return }

        phase    = .absorbed
        pressure = 0
        progress = 0
    }

    mutating func goHome() {
        guard phase == .held || phase == .pressed else { return }

        phase    = .returning
        progress = 0
    }

    /// Goes on by `time` seconds, held at `pointer` and kept inside `stage` from side to side.
    mutating func step(
        _ time         : Double,
        towards pointer: CGPoint,
        within stage   : CGRect = .infinite
    ) {
        // A frame that came late does not throw it.
        let time = min(max(time, 0), 1.0 / 30)
        switch phase {
        case .pressed:
            pressure = min(1, pressure + time / Self.hold)
        case .held:
            lift += (1 - lift) * (1 - exp(-time * 16))
            if let age, age < Self.collapse {
                self.age = age + time
                fall(time, into: pointer)
                return
            }
            if let age { self.age = age + time }
            follow(time, pointer, within: stage)
            open(time)
        case .absorbed:
            // One that was sent, not carried, comes off the page as it goes.
            lift    += (1 - lift) * (1 - exp(-time * 16))
            open(time)
            progress = min(1, progress + time / Self.absorption)
            if progress >= 1 { phase = .done }
        case .returning:
            progress = min(1, progress + time / Self.homecoming)
            let pace = 1 - exp(-time * 18)
            center.x    += (source.midX - center.x) * pace
            center.y    += (source.midY - center.y) * pace
            size.width  += (source.width - size.width) * pace
            size.height += (source.height - size.height) * pace
            swell       += (1 - swell) * pace
            pressure    *= 1 - pace
            lift         = min(lift, 1 - progress)
            if progress >= 1 { phase = .done }
        case .done:
            break
        }
    }

    private mutating func fall(_ time: Double, into point: CGPoint) {
        let pace = 1 - exp(-time * 26)
        center.x    += (point.x - center.x) * pace
        center.y    += (point.y - center.y) * pace
        size.width  += (carriedSize.width - size.width) * pace
        size.height += (carriedSize.height - size.height) * pace
        swell       += (0.2 - swell) * pace
        pressure     = 0
    }

    private mutating func follow(_ time: Double, _ pointer: CGPoint, within stage: CGRect) {
        let stiffness = 520.0
        let damping   = 34.0
        // Over the pointer, which shows where the piece would go.
        let reach    = size.width / 2 + 8
        let side     = stage.width > 2 * reach ? min(max(pointer.x, stage.minX + reach), stage.maxX - reach) : pointer.x
        let aim      = CGPoint(x: side, y: pointer.y - size.height / 2 - Self.clearance)
        velocity.dx += ((aim.x - center.x) * stiffness - velocity.dx * damping) * time
        velocity.dy += ((aim.y - center.y) * stiffness - velocity.dy * damping) * time
        center.x    += velocity.dx * time
        center.y    += velocity.dy * time
        let pace     = 1 - exp(-time * 11)
        size.width  += (carriedSize.width - size.width) * pace
        size.height += (carriedSize.height - size.height) * pace
    }

    /// Back to its own size, a little past it and back.
    private mutating func open(_ time: Double) {
        swelling += ((1 - swell) * 380 - swelling * 22) * time
        swell    += swelling * time
    }
}
