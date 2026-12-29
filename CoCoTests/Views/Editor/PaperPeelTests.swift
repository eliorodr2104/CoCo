#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// How the card of a comment comes off the text.
@MainActor
@Suite("Paper peel", .timeLimit(.minutes(1)))
final class PaperPeelTests: EditorBench {

    private static let size = CGSize(width: 200, height: 100)

    /// Whether something is drawn at a height of a card that is 100 high.
    private func isDrawn(_ y: CGFloat, at progress: Double) throws -> Bool {
        let view = NSHostingView(rootView: Color.red.frame(width: 200, height: 100).modifier(PaperPeel(progress: progress)))
        view.frame.size    = Self.size
        window.contentView = view
        window.layoutIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = CGFloat(image.pixelsWide) / view.bounds.width
        let color = image.colorAt(x: Int(100 * scale), y: Int(y * scale))?.usingColorSpace(.sRGB)
        return (color?.redComponent ?? 0) * (color?.alphaComponent ?? 0) > 0.5
    }

    @Test("It begins folded over the line and lifted, and ends flat in its place without a shadow")
    func ends() {
        let start = PaperPeel(progress: 0)
        #expect(start.reveal < 0.3 && start.rise > 0 && start.scale < 1)
        #expect(start.shadow.opacity > 0 && start.shadow.radius > 0)

        let end = PaperPeel(progress: 1)
        #expect(end.reveal == 1 && end.rise == 0 && end.scale == 1)
        #expect(end.shadow == (0, 0, 0))
    }

    @Test("It only ever goes one way: more of it is there, and it is closer to its place")
    func unfolds() {
        let steps = stride(from: 0, through: 1, by: 0.05).map(PaperPeel.init(progress:))
        for (one, next) in zip(steps, steps.dropFirst()) {
            #expect(next.reveal > one.reveal && next.rise < one.rise && next.scale > one.scale)
            #expect(next.shadow.opacity < one.shadow.opacity)
        }
        // A spring may go past the end.
        #expect(PaperPeel(progress: 1.1).shadow.opacity == 0 && PaperPeel(progress: 1.1).scale == 1)
    }

    @Test("Half way its lower part is still folded, and takes its room all the same")
    func reveals() throws {
        #expect(try isDrawn(20, at: 0.5) && !isDrawn(90, at: 0.5))
        #expect(try isDrawn(20, at: 1) && isDrawn(90, at: 1))
        for progress in [0, 0.5, 1] {
            let view = NSHostingView(rootView: Color.red.frame(width: 200, height: 100).modifier(PaperPeel(progress: progress)))
            #expect(view.fittingSize == Self.size)
        }
    }

    /// The first picture of a card, right after it was made.
    private func firstPicture(reducesMotion: Bool) throws -> NSColor? {
        let comments = CodeComments()
        let comment  = CodeComment(
            on   : "a",
            at   : CodeAnchor(path: "a.swift", lines: 1...1, baseHash: ""),
            in   : URL(filePath: "/tmp"),
            range: NSRange(location: 0, length: 1)
        )
        let card = NSHostingView(
            rootView: EditorCommentCard(
                comment : comment,
                comments: comments,
                style   : EditorStyle(theme: .graphite, appearance: .light, typography: .default),
                boxWidth: EditorCommentCard.boxWidth(in: 420, inset: 40),
                inset   : 40,
                onLeave : { _ in },
                onHeight: { _ in }
            )
            .environment(\._accessibilityReduceMotion, reducesMotion)
        )
        window.contentView = card
        window.layoutIfNeeded()
        let image = try #require(card.bitmapImageRepForCachingDisplay(in: card.bounds))
        card.cacheDisplay(in: card.bounds, to: image)
        let scale = CGFloat(image.pixelsWide) / card.bounds.width
        // On the ground of the person's words.
        return image.colorAt(x: Int(46 * scale), y: Int(32 * scale))
    }

    @Test("With less motion the card is there at once")
    func rests() throws {
        let still = try firstPicture(reducesMotion: true)
        #expect(try firstPicture(reducesMotion: true) == still)
        #expect(try firstPicture(reducesMotion: false) != still)
    }
}
#endif
