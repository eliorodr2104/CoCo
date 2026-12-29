#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("A row's symbols")
struct SymbolImageTests {

    private func key(_ color: NSColor, _ appearance: NSAppearance.Name) -> SymbolImageKey {
        SymbolImageKey(name: "terminal", size: 11, weight: .regular, color: color, appearance: appearance)
    }

    /// How light what is drawn of `image` is.
    private func lightness(of image: NSImage, in appearance: NSAppearance) throws -> CGFloat {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 40, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        appearance.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: NSRect(x: 0, y: 0, width: 40, height: 40))
            NSGraphicsContext.restoreGraphicsState()
        }
        let drawn = (0 ..< 1_600).compactMap { bitmap.colorAt(x: $0 % 40, y: $0 / 40) }.filter { $0.alphaComponent > 0.5 }
        try #require(!drawn.isEmpty)
        return drawn.map(\.brightnessComponent).reduce(0, +) / CGFloat(drawn.count)
    }

    @Test("The same look is the same picture, though its colour is made on each use")
    func makesItOnce() throws {
        let appearance = try #require(NSAppearance(named: .darkAqua))
        var pictures: [NSImage] = []
        appearance.performAsCurrentDrawingAppearance {
            for _ in 0 ..< 2 {
                TranscriptRowView.symbolImage(for: key(.labelColor.withAlphaComponent(0.65), .darkAqua)).map { pictures.append($0) }
            }
        }
        try #require(pictures.count == 2)
        #expect(pictures[0] === pictures[1])
    }

    @Test("Light and dark each have their own, in the colour of that appearance")
    func followsTheAppearance() throws {
        let color = NSColor(name: nil) { $0.isDark ? .white : .black }
        var pictures: [NSAppearance.Name: NSImage] = [:]
        for name in [NSAppearance.Name.aqua, .darkAqua, .aqua] {
            let appearance = try #require(NSAppearance(named: name))
            var image: NSImage?
            appearance.performAsCurrentDrawingAppearance { image = TranscriptRowView.symbolImage(for: key(color, name)) }
            let made = try #require(image)
            if let before = pictures[name] { #expect(before === made) }
            pictures[name] = made
            #expect(try lightness(of: made, in: appearance) == (name == .aqua ? 0 : 1))
        }
        #expect(pictures[.aqua] !== pictures[.darkAqua])
    }
}
#endif
