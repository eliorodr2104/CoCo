#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Pictures the transcript takes of its rows, and where it stays")
struct TranscriptPicturesTests {

    private let source = InMemoryConversationSource()
    private let chat   = UUID()
    private let agent  = UUID()
    /// Many times as high as the viewport.
    private let long   = String(repeating: "Some words of a very long message.\n\n", count: 200)

    /// The chat in a window that is never shown.
    private func open() async -> (TranscriptController, NSWindow) {
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(chat)
        await controller.settle()
        return (controller, window)
    }

    private func refresh(_ controller: TranscriptController) async {
        controller.refresh()
        await controller.settle()
    }

    private func replyView(in controller: TranscriptController) throws -> TranscriptRowView {
        let index = try #require(controller.rows.lastIndex { $0.item.messageID != nil })
        return try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell).rowView
    }

    @Test("An answer being written is never pictured; once it is over it is, and not under Reduce Motion", arguments: [false, true])
    func picturesOnlyTheEnd(reducesMotion: Bool) async throws {
        await source.appendMessage(in: chat, authorID: nil, text: "Write")
        await source.appendEvent(in: chat, authorID: agent, type: .executionStarted)
        let reply = await source.appendMessage(in: chat, authorID: agent, text: "So.", delivery: .responding)
        let (controller, window) = await open()
        defer { window.close() }
        controller.reducesMotion = { reducesMotion }

        for part in 1 ... 5 {
            await source.updateMessage(reply.id, in: chat, text: String(repeating: long, count: part))
            await refresh(controller)
        }
        try #require(controller.runningTurn != nil)
        let view = try replyView(in: controller)
        #expect(view.bounds.height > 5_000)
        #expect(view.documentCaptures == 0)

        await source.updateMessage(reply.id, in: chat, delivery: .completed)
        await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted)
        await refresh(controller)
        #expect(controller.runningTurn == nil)
        #expect(view === (try replyView(in: controller)))
        #expect(reducesMotion ? view.documentCaptures == 0 : (1 ... 2).contains(view.documentCaptures))
    }

    @Test("Only what is in sight of an answer is pictured")
    func picturesWhatIsInSight() async throws {
        await source.appendMessage(in: chat, authorID: agent, text: long)
        let (controller, window) = await open()
        defer { window.close() }
        let view    = try replyView(in: controller)
        let picture = try #require(view.captureDocumentImage())
        #expect(view.bounds.height > 3_000)
        #expect(picture.frame.height <= 600)
        #expect(view.visibleRect.contains(picture.frame))
        #expect(CGFloat(picture.image.height) <= 600 * window.backingScaleFactor)
    }

    /// Whether anything is drawn in each row of pixels of `image`, from the top.
    private func ink(in image: CGImage) throws -> [Bool] {
        let bitmap = NSBitmapImageRep(cgImage: image)
        return (0 ..< bitmap.pixelsHigh).map { y in
            (0 ..< bitmap.pixelsWide).contains { (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.1 }
        }
    }

    @Test("While the sweep plays, what it does not cover of the answer is drawn as ever")
    func drawsAroundTheSweep() async throws {
        await source.appendMessage(in: chat, authorID: agent, text: long)
        let (controller, window) = await open()
        defer { window.close() }
        let view   = try replyView(in: controller)
        let area   = CGRect(x: 0, y: 1_000, width: view.bounds.width, height: 400)
        let covers = CGRect(x: 0, y: 1_000, width: view.bounds.width, height: 200)
        view.blurMorph  = MetalBlurMorphView(frame: covers)
        view.isMorphing = true
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: area))
        view.cacheDisplay(in: area, to: bitmap)
        view.endBlurMorph()

        let rows = try ink(in: #require(bitmap.cgImage))
        #expect(!rows[..<(rows.count / 2)].contains(true))
        #expect(rows[(rows.count / 2)...].contains(true))
    }

    @Test("What was in sight before the turn ended keeps its place in what is in sight after")
    func placesThePicture() throws {
        let context = try #require(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(.black)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let before = (image: try #require(context.makeImage()), frame: CGRect(x: 0, y: 10, width: 2, height: 2))
        let after  = try #require(TranscriptRowView.image(of: before, in: CGRect(x: 0, y: 11, width: 2, height: 4)))
        #expect(after.width == 4 && after.height == 8)
        #expect(try ink(in: after) == [true, true, false, false, false, false, false, false])
    }

    @Test("A sent message flies as what is in sight of it")
    func fliesInSight() async throws {
        await source.appendMessage(in: chat, authorID: agent, text: "Hello")
        let (controller, window) = await open()
        defer { window.close() }
        var held: [(frame: CGRect, image: NSImage)] = []
        controller.onHeldBubble = { held.append(($1, $2)) }
        controller.holdNextSent()
        await source.appendMessage(in: chat, authorID: nil, text: long)
        await refresh(controller)

        let last = try #require(held.last)
        #expect(controller.rows.contains { $0.geometry.surface.height > 3_000 })
        #expect(last.image.size == last.frame.size)
        #expect(last.frame.height > 0 && last.frame.height <= 600)
    }

    @Test("A reader at the start of a full window stays where they are when something arrives")
    func staysWithTheReader() async throws {
        for number in 1 ... TranscriptWindow.messageLimit {
            await source.appendMessage(in: chat, authorID: agent, text: "Message \(number), which is long enough to have a line.")
        }
        let (controller, window) = await open()
        defer { window.close() }
        while controller.window?.isAtOldest == false {
            controller.loadOlder()
            await controller.settle()
        }
        controller.setVisibleTop(0)
        await controller.settle()
        try #require(controller.window?.messages.count == TranscriptWindow.messageLimit)
        let first = try #require(controller.rows.first { $0.item.messageID != nil }?.item.id)
        let place = controller.frameMap()[first]
        let top   = controller.visibleTop

        await source.appendMessage(in: chat, authorID: agent, text: "New")
        await refresh(controller)
        #expect(controller.window?.messages.count == TranscriptWindow.messageLimit)
        #expect(controller.window?.isAtNewest == false)
        #expect(controller.frameMap()[first] == place)
        #expect(controller.visibleTop == top)
        #expect(controller.newActivity == .messages && controller.newMessageCount == 1)
    }
}
#endif
