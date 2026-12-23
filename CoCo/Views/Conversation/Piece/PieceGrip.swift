#if os(macOS)
import AppKit

/// Takes pieces out of the chat with the mouse: by keeping it pressed on a card, or by moving off with its header
/// or with selected words. It listens before the views do, so rows drawn by AppKit and cards made of SwiftUI are
/// taken in the same way, and a click, a selection or a button goes on as it would until a piece comes off.
@MainActor
final class PieceGrip {

    struct Source {
        /// Whether it comes off as soon as the pointer moves, as its header does: there is nothing to select.
        let isLoose: Bool
        /// Its picture is made only once it is needed.
        let load   : () -> PieceFlight.Load?
        /// Called as it comes off, for whatever the press had begun.
        let onGrab : () -> Void
        /// Called once it is let go, with whether the message has it.
        let onDrop : (_ isTaken: Bool) -> Void
    }

    /// Before this a press is a click, and shows nothing.
    private static let patience = Duration.milliseconds(130)
    private static let slack: CGFloat = 4

    /// What is under the pointer, or nil for what cannot be taken.
    var find: (NSEvent) -> Source? = { _ in nil }

    private let flight : PieceFlight
    private var monitor: Any?
    private var source : Source?
    private var start  : NSEvent?
    private var waiting: Task<Void, Never>?
    private var isHeld = false

    init(flight: PieceFlight) {
        self.flight = flight
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            guard let self else { return event }

            return self.follow(event)
        }
    }

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        waiting?.cancel()
    }

    /// Takes part in `event`, and gives back what the views get of it.
    func follow(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .leftMouseDown:
            if isHeld {
                // The mouse went up where it was not heard. The piece goes home.
                flight.isOverComposer = false
                source?.onDrop(flight.drop())
            }
            letGo()
            guard event.clickCount == 1, event.modifierFlags.isDisjoint(with: [.command, .shift, .control, .option]),
                  let found = find(event) else { return event }

            source  = found
            start   = event
            waiting = Task { [weak self] in
                do { try await Task.sleep(for: Self.patience) } catch { return }
                self?.press()
            }
            return event

        case .leftMouseDragged:
            guard let source, let start else { return event }

            if isHeld {
                flight.move(to: Self.point(of: event))
                return nil
            }
            guard hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y) > Self.slack
            else { return event }

            if source.isLoose {
                press()
                flight.grab(at: Self.point(of: event))
                return isHeld ? nil : event
            }
            // It moves on to select, as any press.
            letGo()
            return event

        case .leftMouseUp:
            guard isHeld else {
                letGo()
                return event
            }

            flight.move(to: Self.point(of: event))
            let onDrop = source?.onDrop
            let isTaken = flight.drop()
            letGo()
            onDrop?(isTaken)
            // What the press was on hears that it ended, and somewhere else.
            return NSEvent.mouseEvent(
                with         : .leftMouseUp,
                location     : NSPoint(x: -10_000, y: -10_000),
                modifierFlags: event.modifierFlags,
                timestamp    : event.timestamp,
                windowNumber : event.windowNumber,
                context      : nil,
                eventNumber  : event.eventNumber,
                clickCount   : 1,
                pressure     : 0
            )

        default:
            return event
        }
    }

    private func press() {
        waiting?.cancel()
        waiting = nil
        guard let source, let start else { return }

        // Before the next one is drawn, whose place would else be told that this one is over.
        flight.settle()
        guard flight.load == nil, let load = source.load() else { return }

        flight.press(load, at: Self.point(of: start)) { [weak self] in
            self?.isHeld = true
            source.onGrab()
        }
    }

    private func letGo() {
        waiting?.cancel()
        waiting = nil
        if !isHeld { flight.release() }
        source  = nil
        start   = nil
        isHeld  = false
    }

    /// In SwiftUI's global space, which grows down from the top of the window.
    private static func point(of event: NSEvent) -> CGPoint {
        CGPoint(x: event.locationInWindow.x, y: (event.window?.frame.height ?? 0) - event.locationInWindow.y)
    }
}
#endif
