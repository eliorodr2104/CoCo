#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Quote card over the conversation")
struct QuoteCardViewTests {

    /// The composer's place in a window that can be moved, as a pane and a growing draft do.
    private struct Stage: View {

        let model: QuoteCardModel
        let side : CGFloat
        let top  : CGFloat

        @State
        private var shelf = CGRect.zero

        var body: some View {
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("composer")) } action: { shelf = $0 }
                .overlay(alignment: .topLeading) { QuoteCardView(model: model, shelf: $shelf) }
                .coordinateSpace(.named("composer"))
                .frame(width: 500, height: 100)
                .padding(.leading, side)
                .padding(.top, top)
                .frame(width: 900, height: 700, alignment: .topLeading)
                .ignoresSafeArea()
        }
    }

    @Test("It goes sideways with the composer, and stays at its height as that grows, as far as there is room")
    func staysInItsPlace() async throws {
        let model    = QuoteCardModel()
        let composer = ComposerViewModel(recipient: "CoCo")
        let host     = NSHostingView(rootView: Stage(model: model, side: 100, top: 550))
        let window   = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }

        func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        func field() -> CGRect? {
            views(in: host).first { $0 is ComposerTextView }.flatMap { $0.globalFrame(of: $0.bounds) }
        }
        /// Where the card's field comes to rest.
        func settled() async throws -> CGRect {
            var last: CGRect?
            for _ in 0 ..< 100 {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(20))
                let next = field()
                if let next, next == last { return next }
                last = next
            }
            return try #require(last)
        }

        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        let quote = MessageQuote(messageID: UUID(), authorID: UUID(), text: "words")
        let words = CGRect(x: 300, y: 200, width: 80, height: 17)
        model.open(quote, from: QuoteOrigin(lines: [words]), in: composer) { nil }
        let opened = try await settled()
        // Under the words it is about, wherever the composer is in the window.
        #expect(opened.minY > words.maxY && opened.minY < words.maxY + 60)
        #expect(opened.minX < words.minX && opened.maxX > words.maxX)

        host.rootView = Stage(model: model, side: 160, top: 550)
        let beside = try await settled()
        #expect(beside == opened.offsetBy(dx: 60, dy: 0))

        host.rootView = Stage(model: model, side: 160, top: 500)
        #expect(try await settled() == beside)

        // No room for it there any more: it stays clear of the composer.
        host.rootView = Stage(model: model, side: 160, top: 220)
        let pushed = try await settled()
        #expect(pushed.minY < beside.minY && pushed.maxY < 220)
    }
}
#endif
