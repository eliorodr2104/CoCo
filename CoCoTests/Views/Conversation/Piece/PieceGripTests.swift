#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
struct PieceGripTests {

    private let flight = PieceFlight()

    private func event(_ type: NSEvent.EventType, _ x: CGFloat) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with         : type,
            location     : CGPoint(x: x, y: 50),
            modifierFlags: [],
            timestamp    : 0,
            windowNumber : 0,
            context      : nil,
            eventNumber  : 0,
            clickCount   : 1,
            pressure     : 1
        ))
    }

    private func grip(isLoose: Bool, onDrop: @escaping (Bool) -> Void = { _ in }) throws -> PieceGrip {
        let image = try #require(QuoteLiftRenderer.context(width: 4, height: 4)?.makeImage())
        let quote = MessageQuote(messageID: UUID(), authorID: UUID(), text: "swift test", kind: .command)
        let grip  = PieceGrip(flight: flight)
        grip.find = { _ in
            PieceGrip.Source(
                isLoose: isLoose,
                load   : { PieceFlight.Load(quote: quote, image: image, source: CGRect(x: 0, y: 0, width: 200, height: 40), radius: 8) },
                onGrab : {},
                onDrop : onDrop
            )
        }
        return grip
    }

    @Test("A click on a card, and a drag through its words, are the views' as before")
    func passesOn() throws {
        let grip = try grip(isLoose: false)
        for (type, x) in [(NSEvent.EventType.leftMouseDown, 10.0), (.leftMouseUp, 10), (.leftMouseDown, 10), (.leftMouseDragged, 60), (.leftMouseUp, 60)] {
            let event = try event(type, x)
            #expect(grip.follow(event) === event)
        }
        #expect(flight.load == nil)
    }

    @Test("Moved by its header it comes off at once, the views hear nothing more, and the next can follow it")
    func comesOff() throws {
        var drops: [Bool] = []
        flight.onTake = { _, _ in true }
        let grip = try grip(isLoose: true) { drops.append($0) }
        for isOver in [true, false] {
            _ = grip.follow(try event(.leftMouseDown, 10))
            #expect(grip.follow(try event(.leftMouseDragged, 60)) == nil)
            #expect(flight.pointer?.x == 60)
            flight.isOverComposer = isOver
            #expect(try #require(grip.follow(try event(.leftMouseUp, 90))).locationInWindow.x < 0)
        }
        #expect(drops == [true, false])
    }

    @Test("A piece whose mouse went up unheard goes home at the next press")
    func lostEnd() throws {
        var drops: [Bool] = []
        let grip = try grip(isLoose: true) { drops.append($0) }
        _ = grip.follow(try event(.leftMouseDown, 10))
        _ = grip.follow(try event(.leftMouseDragged, 60))
        _ = grip.follow(try event(.leftMouseDown, 10))
        #expect(drops == [false] && flight.pointer == nil)
    }
}
#endif
