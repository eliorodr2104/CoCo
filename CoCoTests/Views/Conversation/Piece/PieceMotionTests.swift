import CoreGraphics
import Testing
@testable import CoCo

struct PieceMotionTests {

    private let source = CGRect(x: 0, y: 0, width: 700, height: 200)

    private func run(_ motion: inout PieceMotion, for seconds: Double, towards point: CGPoint = .zero) {
        for _ in 0 ..< Int(seconds * 60) { motion.step(1.0 / 60, towards: point) }
    }

    @Test("Held, it gets to the pointer without flying off, and draws in to a size that is easy to carry")
    func held() {
        var motion = PieceMotion(source: source)
        run(&motion, for: 1, towards: CGPoint(x: 500, y: 800))
        #expect(abs(motion.center.x - 500) < 1 && abs(motion.frame.maxY + PieceMotion.clearance - 800) < 1)
        #expect(motion.size.width < 320 && abs(motion.size.width / motion.size.height - source.width / source.height) < 0.01)
        #expect(motion.lift > 0.99 && motion.phase == .held)
    }

    @Test("A late frame does not throw it")
    func lateFrame() {
        var motion = PieceMotion(source: source)
        motion.step(5, towards: CGPoint(x: 500, y: 800))
        #expect(motion.center.y < 800)
    }

    @Test("Drawn in or on its way home, it ends, and only once")
    func ends() {
        var absorbed = PieceMotion(source: source)
        absorbed.absorb()
        absorbed.goHome()
        run(&absorbed, for: PieceMotion.absorption + 0.05)
        #expect(absorbed.phase == .done && absorbed.progress == 1)

        var returning = PieceMotion(source: source)
        run(&returning, for: 0.5, towards: CGPoint(x: 500, y: 800))
        returning.goHome()
        run(&returning, for: PieceMotion.homecoming + 0.05)
        #expect(returning.phase == .done && hypot(returning.center.x - source.midX, returning.center.y - source.midY) < 6)
    }

    @Test("Held at the edge, it stays whole in sight")
    func staysInside() {
        var motion = PieceMotion(source: source)
        for _ in 0 ..< 90 { motion.step(1.0 / 60, towards: CGPoint(x: 205, y: 500), within: CGRect(x: 200, y: 0, width: 800, height: 900)) }
        #expect(motion.frame.minX >= 200)
    }

    @Test("Pressed, it stays where it is and blurs; let go before the end it is as it was")
    func pressedAndLetGo() {
        var motion = PieceMotion(source: source, press: CGPoint(x: 70, y: 100))
        motion.push()
        run(&motion, for: PieceMotion.hold / 2, towards: CGPoint(x: 500, y: 800))
        #expect(motion.press == CGPoint(x: 0.1, y: 0.5) && motion.frame == source)
        #expect(motion.blur > 0.3 && motion.pressure < 1)

        motion.goHome()
        run(&motion, for: PieceMotion.homecoming + 0.05)
        #expect(motion.phase == .done && motion.blur < 0.05)
    }

    @Test("Pressed off, it falls into the point it was pressed at, then opens sharp behind a wave")
    func collapses() {
        let point  = CGPoint(x: 600, y: 40)
        var motion = PieceMotion(source: source, press: point)
        motion.push()
        run(&motion, for: PieceMotion.hold + 0.05, towards: point)
        #expect(motion.pressure == 1)

        motion.grab()
        run(&motion, for: PieceMotion.collapse, towards: point)
        #expect(motion.frame.width < source.width / 4 && hypot(motion.center.x - point.x, motion.center.y - point.y) < 40)
        #expect(motion.blur == 1 && motion.wave < 0.1)

        run(&motion, for: PieceMotion.rippling + 0.1, towards: point)
        #expect(motion.blur == 0 && motion.wave == 1 && abs(motion.swell - 1) < 0.02)
    }

    @Test("Under Reduce Motion it comes off as it is")
    func calm() {
        var motion = PieceMotion(source: source, press: .zero)
        motion.push()
        motion.grab(isCalm: true)
        #expect(motion.phase == .held && motion.blur == 0 && motion.wave == 1)
    }
}
