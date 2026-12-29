#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("The sweep over a finished reply")
struct TranscriptRevealTests {

    @Test("A reply longer than a texture is pictured only where it is on screen")
    func longReply() async throws {
        let source = InMemoryConversationSource()
        let id     = UUID()
        await source.appendMessage(
            in: id, authorID: UUID(), text: (0 ..< 1_200).map { "Paragraph \($0)" }.joined(separator: "\n\n")
        )
        let controller = TranscriptController(source: source, workspace: SystemWorkspaceOpening())
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.open(id)
        for _ in 0 ..< 500 where !controller.rows.contains(where: { $0.item.messageID != nil }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        controller.collectionView.layoutSubtreeIfNeeded()

        let index = try #require(controller.rows.firstIndex { $0.item.messageID != nil })
        let cell  = try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)
        #expect(cell.rowView.bounds.height > CGFloat(MetalBlurMorphView.maxTextureSide))

        let picture = try #require(cell.rowView.captureDocumentImage())
        #expect(picture.frame.height <= 600)
        #expect(cell.rowView.visibleRect.contains(picture.frame))
        #expect(picture.image.height <= MetalBlurMorphView.maxTextureSide)
        cell.rowView.playBlurMorph(from: picture)
        cell.rowView.endBlurMorph()
    }

    @Test("What was pictured stays on its lines when the row has moved since")
    func alignsPictures() throws {
        // Four points at 2x: the top half is red, the bottom half is clear.
        let context = try #require(CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 4, width: 8, height: 4))
        let image   = try #require(context.makeImage())
        let picture = (image: image, frame: CGRect(x: 0, y: 10, width: 4, height: 4))

        #expect(TranscriptRowView.image(of: picture, in: picture.frame) === image)

        // Red is on points 10 and 11 of the row, which are the second and third from 9 on.
        let moved = try #require(TranscriptRowView.image(of: picture, in: CGRect(x: 0, y: 9, width: 4, height: 6)))
        #expect(moved.width == 8 && moved.height == 12)
        let pixels = NSBitmapImageRep(cgImage: moved)
        let reds   = (0 ..< 12).filter { (pixels.colorAt(x: 4, y: $0)?.alphaComponent ?? 0) > 0.5 }
        #expect(reds == [2, 3, 4, 5])
    }
}
#endif
