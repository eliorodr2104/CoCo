#if os(macOS)
import AppKit
import Metal
import QuartzCore
import SwiftUI
import Testing
@testable import CoCo

/// Metal ends the app when asked for a texture over its limit, so each of these fails by crashing.
@MainActor
@Suite("Texts larger than a texture", .enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct MetalTextureLimitTests {

    private let limit = MetalBlurMorphView.maxTextureSide

    private func image(width: Int, height: Int) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        return try #require(context.makeImage())
    }

    @Test("A picture over the limit on either side has no texture")
    func morphTexture() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        #expect(MetalBlurMorphView.makeTexture(from: try image(width: 2, height: limit), device: device)?.height == limit)
        #expect(MetalBlurMorphView.makeTexture(from: try image(width: 2, height: limit + 1), device: device) == nil)
        #expect(MetalBlurMorphView.makeTexture(from: try image(width: limit + 1, height: 2), device: device) == nil)
    }

    @Test("A sweep into a picture over the limit ends at once")
    func morphFallsBack() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = MetalBlurMorphView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        window.contentView?.addSubview(view)

        var isDone = false
        view.play(from: nil, to: try image(width: 2, height: limit + 1)) { isDone = true }
        #expect(isDone)
    }

    @Test("A label draws a line of any length and any height, before and after it has a width", arguments: [
        String(repeating: "many words ", count: 2_000),
        String(repeating: "line\n", count: 2_000),
    ])
    func label(text: String) throws {
        let run  = MetalBlurTextRun(text: text, font: .systemFont(ofSize: 12.5), color: .primary)
        let view = MetalBlurText.RenderView()
        // One run is cut in its middle, several each at its end.
        view.configure(runs: [run], duration: 0)
        view.configure(runs: [run, run], duration: 0)

        // The room a label is given can be over the limit too.
        view.configure(runs: [MetalBlurTextRun(text: "short", font: run.font, color: .primary)], duration: 0)
        view.frame = NSRect(x: 0, y: 0, width: 40_000, height: 20)
        view.layoutSubtreeIfNeeded()
        let layer = try #require(view.layer?.sublayers?.compactMap { $0 as? CAMetalLayer }.first)
        #expect(layer.drawableSize.width == CGFloat(limit))

        view.configure(runs: [run], duration: 0)
        view.frame.size.width = 300
        view.layoutSubtreeIfNeeded()
    }
}
#endif
