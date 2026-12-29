#if os(macOS)
import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("The way back to the end, over the composer", .serialized)
struct ComposerScrollPillTests {

    private enum Staged: CaseIterable {
        case quote, quotes, image, imageAndQuotes, longText
    }

    @Test("Whatever is staged over the field, the pill stays as far from the composer", arguments: Staged.allCases)
    private func standsAsFar(staged: Staged) async throws {
        let model  = ComposerViewModel(recipient: "CoCo")
        let host   = NSHostingView(rootView: Pane(model: model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask  : [.borderless],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }

        let empty       = try await gap(in: host, of: model)
        let emptyHeight = model.height
        stage(staged, in: model)
        let gap = try await gap(in: host, of: model)

        #expect(model.height > emptyHeight + 10)
        #expect(abs(gap - empty) < 0.5)

        // And back, when it is all taken away.
        model.draftQuotes.forEach { model.removeQuote(id: $0.id) }
        model.attachments = []
        model.typedDraft  = ""
        #expect(try await abs(self.gap(in: host, of: model) - empty) < 0.5)
        #expect(abs(model.height - emptyHeight) < 0.5)
    }

    @Test("A long title that gives way to a short one is never seen past the pill")
    func cutsTitleOnItsWayOut() async throws {
        func pill(_ title: String) -> some View {
            Color.clear
                .frame(width: 100, height: 40)
                .composerScrollPill(pill: .init(title: title, isAccent: false, newMessages: 0), onTap: {})
                .frame(width: 600, height: 300)
        }
        let host   = NSHostingView(rootView: pill(String(repeating: "Scroll to end ", count: 3)))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask  : [.borderless],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed = false
        window.contentView          = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        func render(in view: NSView) -> MetalBlurText.RenderView? {
            view as? MetalBlurText.RenderView ?? view.subviews.lazy.compactMap { render(in: $0) }.first
        }
        let label = try #require(render(in: host))
        let metal = try #require(label.layer?.sublayers?.compactMap { $0 as? CAMetalLayer }.first)
        let long  = label.bounds.width

        host.rootView = pill("End")
        for _ in 0..<40 where label.bounds.width >= long {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(600))
        host.layoutSubtreeIfNeeded()
        #expect(label.bounds.width < long)
        // The capsule goes on 14 points past the title. Half a point is for what is rounded to pixels.
        #expect(label.visibleRect.maxX <= label.bounds.maxX + 14.5)
        // With Reduce Motion there is no title on its way out. Otherwise it is wider than the pill, and only cut.
        if !MotionPreferences.reducesMotion { #expect(metal.frame.maxX > label.bounds.maxX + 14) }
    }

    private func stage(_ staged: Staged, in model: ComposerViewModel) {
        let image = MessageAttachment(name: "a.png", kind: .png, byteCount: 10, file: "a.png")
        switch staged {
            case .quote:
                model.saveQuote(quote("one"))
            case .quotes:
                model.saveQuote(quote("one"))
                model.saveQuote(quote("two"))
            case .image:
                model.addAttachments([image])
            case .imageAndQuotes:
                model.addAttachments([image])
                model.saveQuote(quote("one"))
                model.saveQuote(quote("two"))
            case .longText:
                model.typedDraft = "one\ntwo\nthree\nfour"
        }
    }

    private func quote(_ text: String) -> MessageQuote {
        MessageQuote(messageID: UUID(), authorID: UUID(), text: text)
    }

    /// From the middle of the pill, where its title is, to the top of the composer's layout, once all is at rest.
    private func gap(in host: NSView, of model: ComposerViewModel) async throws -> CGFloat {
        var last: CGFloat?
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let title = try #require(title(in: host))
            let gap   = host.bounds.height - model.height - host.convert(title.bounds, from: title).midY
            if let last, abs(gap - last) < 0.01 { return gap }
            last = gap
        }
        return try #require(last)
    }

    private func title(in view: NSView) -> NSView? {
        if String(describing: type(of: view)).contains("MetalBlurText") { return view }

        return view.subviews.lazy.compactMap { title(in: $0) }.first
    }

    private struct Pane: View {

        let model: ComposerViewModel

        var body: some View {
            ZStack(alignment: .bottom) {
                Color.clear
                ConversationComposer(
                    viewModel             : model,
                    sendsWithCommandReturn: false,
                    onSend                : {},
                    onStop                : {},
                    onAttach              : { _ in },
                    scrollPill            : .init(title: "Scroll to end", isAccent: false, newMessages: 0)
                )
            }
        }
    }
}
#endif
