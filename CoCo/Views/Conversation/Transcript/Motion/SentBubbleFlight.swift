#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// SentBubbleFlight carries a sent message out of the composer and into its bubble in the transcript.
///
/// `lift(from:)` pictures the draft's text where the field shows it and raises it on Liquid Glass out
/// of the composer, while the transcript lays out the message's row but holds it undrawn. Once the transcript reports that row
/// (`aim(at:image:messageID:)`), the bubble flies onto it as its text turns into a picture of the
/// row's bubble and, later in the flight, its glass dissolves, so it lands looking exactly like the
/// row. Landing hands the row back to the transcript, drawn beneath the flight, before the flight goes.
///
/// Frames are in SwiftUI's global space: points down from the top-left of the window's frame.
@Observable
@MainActor
final class SentBubbleFlight {

    struct Launch: Identifiable {

        let id = UUID()

        /// The draft's text as the field drew it.
        let text: NSImage
    }

    /// Space between the text and the edge of the bubble around it, as the transcript draws it.
    static let padding = RowGeometry.bubblePadding

    /// How far above its place in the composer the bubble clears the composer's glass before it
    /// knows where it lands.
    private static let clearance: CGFloat = 20

    private static var liftAnimation: Animation {
        .spring(
            response       : 0.32,
            dampingFraction: 0.82
        )
    }

    // Critically damped near enough that the bubble settles in its row without bouncing.
    private static var flightAnimation: Animation {
        .spring(
            response       : 0.44,
            dampingFraction: 0.9
        )
    }

    private static var turnAnimation: Animation {
        .easeInOut(duration: 0.3)
    }

    // Done before the bubble lands, so it lands as the row draws it.
    private static var dissolveAnimation: Animation {
        .easeInOut(duration: 0.24)
            .delay(0.12)
    }

    private static var abandonAnimation: Animation {
        .easeOut(duration: 0.15)
    }

    /// How long a lifted bubble waits for its row before it gives up and fades.
    private static let patience: Duration = .seconds(1.5)

    private(set) var launch: Launch?

    /// The glass bubble's frame.
    private(set) var frame: CGRect = .zero

    /// The bubble as the transcript draws it, which the text turns into on the way.
    private(set) var bubble: NSImage?

    /// Whether the flight shows the drawn bubble rather than the draft's text on glass.
    private(set) var showsBubble = false

    /// Whether the bubble is on Liquid Glass; it dissolves on the way so it lands as drawn.
    private(set) var showsGlass = true

    /// Called with the message the flight landed on, to show its row.
    @ObservationIgnored
    var onLanded: (UUID) -> Void = { _ in }

    /// Called when a lifted bubble never learnt where it lands, to stop holding its row.
    @ObservationIgnored
    var onAbandoned: () -> Void = {}

    /// Whether a sent message would land in view, so it is worth flying.
    @ObservationIgnored
    var canLift: () -> Bool = { true }

    @ObservationIgnored
    private var start: CGRect = .zero

    @ObservationIgnored
    private var messageID: UUID?


    @ObservationIgnored
    private var deadline: Task<Void, Never>?

    /// Whether a lifted bubble still waits to learn where its message lands.
    var isWaiting: Bool {
        launch != nil && messageID == nil
    }

    /// Pictures the field's text and puts a bubble around it, where it stands; `rise()` then lifts
    /// it. Returns false, lifting nothing, under Reduce Motion, when the field holds no text or when
    /// `canLift` says the message would land out of view.
    @discardableResult
    func lift(from field: ComposerScrollView) -> Bool {
        guard !MotionPreferences.reducesMotion,
              canLift(),
              let (text, textFrame) = Self.picture(of: field.textView)
        else { return false }

        finish()
        start = textFrame.insetBy(
            dx: -Self.padding.width,
            dy: -Self.padding.height
        )
        frame       = start
        bubble      = nil
        showsBubble = false
        showsGlass  = true
        launch      = Launch(text: text)
        deadline    = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.patience)
            } catch {
                return
            }
            self?.abandon()
        }
        return true
    }

    /// Raises the bubble just shown by `lift(from:)` clear of the composer, unless it already flies.
    func rise() {
        guard isWaiting else { return }

        withAnimation(Self.liftAnimation) {
            frame = start.offsetBy(
                dx: 0,
                dy: -(start.height + Self.clearance)
            )
        }
    }

    /// Flies the bubble onto `target`, where the transcript holds the message's row, turning it into
    /// `image`, that row's bubble; a later call for the same message follows the row as it moves.
    func aim(
        at target       : CGRect,
        image           : NSImage,
        messageID landed: UUID
    ) {
        guard launch != nil else {
            onLanded(landed)
            return
        }

        bubble = image
        guard messageID == nil else {
            if messageID == landed {
                withAnimation(Self.flightAnimation) {
                    frame = target
                }
            }
            return
        }

        messageID = landed
        deadline?.cancel()
        withAnimation(Self.turnAnimation) {
            showsBubble = true
        }
        withAnimation(Self.dissolveAnimation) {
            showsGlass = false
        }
        withAnimation(
            Self.flightAnimation,
            completionCriteria: .logicallyComplete
        ) {
            frame = target
        } completion: { [weak self] in
            self?.arrive(landed)
        }
    }

    /// Lands any flight at once, showing its row.
    func finish() {
        if let messageID {
            onLanded(messageID)
        } else if launch != nil {
            onAbandoned()
        }
        clear()
    }

    /// Shows the row beneath the landed bubble and takes the flight away once the row has faded in.
    private func arrive(_ landed: UUID) {
        guard messageID == landed else { return }

        onLanded(landed)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(BubbleFlight.crossFade))
            guard let self, messageID == landed else { return }

            clear()
        }
    }

    private func abandon() {
        guard isWaiting else { return }

        onAbandoned()
        withAnimation(Self.abandonAnimation) {
            clear()
        }
    }

    private func clear() {
        deadline?.cancel()
        deadline    = nil
        launch      = nil
        bubble      = nil
        messageID   = nil
        showsBubble = false
        showsGlass  = true
    }

    /// The text `textView` shows, drawn alone into a picture, with where it stands. Only the glyphs
    /// are drawn: no insertion point or selection.
    private static func picture(of textView: NSTextView) -> (NSImage, CGRect)? {
        guard !textView.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let layoutManager = textView.layoutManager,
              let container     = textView.textContainer,
              let windowHeight  = textView.window?.frame.height
        else { return nil }

        let origin = textView.textContainerOrigin
        let used   = layoutManager.usedRect(for: container)
            .offsetBy(dx: origin.x, dy: origin.y)
            .intersection(textView.visibleRect)
            .integral
        guard !used.isEmpty,
              let rep     = textView.bitmapImageRepForCachingDisplay(in: used),
              let context = NSGraphicsContext(bitmapImageRep: rep)
        else { return nil }

        let glyphs = layoutManager.glyphRange(for: container)
        NSGraphicsContext.saveGraphicsState()
        // The text view's own flipped geometry, with `used` at the picture's origin.
        context.cgContext.translateBy(x: 0, y: used.height)
        context.cgContext.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            layoutManager.drawGlyphs(
                forGlyphRange: glyphs,
                at           : CGPoint(x: origin.x - used.minX, y: origin.y - used.minY)
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: used.size)
        image.addRepresentation(rep)
        let inWindow = textView.convert(used, to: nil)
        let frame    = CGRect(
            x     : inWindow.minX,
            // SwiftUI's global space runs down from the top of the window's frame, title bar included.
            y     : windowHeight - inWindow.maxY,
            width : inWindow.width,
            height: inWindow.height
        )
        return (image, frame)
    }
}
#endif
