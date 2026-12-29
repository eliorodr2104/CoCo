#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI
import Testing
@testable import CoCo

/// The button that takes the place of a line's number, and the lane it stays out of.
@MainActor
@Suite("Line numbers", .serialized, .timeLimit(.minutes(1)))
final class LineNumbersTests: EditorBench {

    private static let line: CGFloat = 18

    /// Neither the file nor its editor keeps them.
    private let comments = CodeComments()
    private var document: EditorDocument?

    private func open(in folder: ProjectFolder, reducesMotion: Bool = false) async throws -> (surface: CodeEditorSurface, numbers: LineNumbers) {
        let (document, surface) = try await editor(of: Self.lines, in: folder, comments: comments)
        self.document = document
        place(surface)
        let numbers = try #require(views(LineNumbers.self, in: surface).first)
        numbers.reducesMotion = { reducesMotion }
        return (surface, numbers)
    }

    /// Beside a line, counted from 1.
    private func point(_ line: Int, x: CGFloat? = nil, in opened: (surface: CodeEditorSurface, numbers: LineNumbers)) throws {
        let point = CGPoint(x: x ?? opened.numbers.frame.width - 18, y: (CGFloat(line) - 0.5) * Self.line)
        opened.numbers.mouseMoved(with: try mouse(.mouseMoved, at: point, in: opened.surface))
    }

    private func leave(_ opened: (surface: CodeEditorSurface, numbers: LineNumbers)) throws {
        opened.numbers.mouseExited(with: try mouse(.mouseMoved, at: .zero, in: opened.surface))
    }

    @Test("The number becomes the button and is one again, and nothing moves or is left over after")
    func morphs() async throws {
        let folder = try ProjectFolder()
        let opened = try await open(in: folder)
        let numbers = opened.numbers
        #expect(numbers.buttons.isEmpty)

        try point(3, in: opened)
        let button = try #require(numbers.buttons[2])
        #expect(numbers.buttons.count == 1 && button.isShown && button.isMoving)
        try await wait { !button.isMoving }
        #expect(button.isShown && button.layer.superlayer === numbers.layer)

        try leave(opened)
        #expect(numbers.buttons[2] === button && !button.isShown && button.isMoving)
        try await wait { numbers.buttons.isEmpty }
        #expect(!button.isMoving && button.layer.superlayer == nil)
    }

    @Test("From line to line one goes as the other comes, and one that is wanted again on its way out stays")
    func follows() async throws {
        let folder = try ProjectFolder()
        let opened = try await open(in: folder)
        let numbers = opened.numbers
        try point(3, in: opened)
        try point(4, in: opened)
        #expect(numbers.buttons.mapValues(\.isShown) == [2: false, 3: true])
        let first = numbers.buttons[2]
        try point(3, in: opened)
        #expect(numbers.buttons[2] === first && numbers.buttons.mapValues(\.isShown) == [2: true, 3: false])
        try await wait { numbers.buttons.count == 1 }
        #expect(numbers.buttons[2] === first && first?.isShown == true && first?.layer.superlayer != nil)
    }

    @Test("The number that fades has the color it is drawn with, in light and in dark", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func color(name: NSAppearance.Name) async throws {
        window.appearance = NSAppearance(named: name)
        let folder = try ProjectFolder()
        let opened = try await open(in: folder)
        try point(3, in: opened)
        let number   = try #require(opened.numbers.buttons[2]?.layer.sublayers?.first)
        let (width, height) = (Int(number.bounds.width.rounded(.up)), Int(number.bounds.height.rounded(.up)))
        let picture  = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        // It has gone from the layer already, but not from what that is made of.
        number.opacity = 1
        number.render(in: try #require(NSGraphicsContext(bitmapImageRep: picture)).cgContext)
        let inks     = (0..<height).flatMap { y in (0..<width).compactMap { picture.colorAt(x: $0, y: y) } }
        let ink      = try #require(inks.max { $0.alphaComponent < $1.alphaComponent }?.usingColorSpace(.sRGB))
        #expect(ink.alphaComponent > 0.05)
        #expect(name == .aqua ? ink.brightnessComponent < 0.3 : ink.brightnessComponent > 0.7)
    }

    @Test("With less motion one takes the place of the other at once")
    func rests() async throws {
        let folder = try ProjectFolder()
        let opened = try await open(in: folder, reducesMotion: true)
        try point(3, in: opened)
        let button = try #require(opened.numbers.buttons[2])
        #expect(button.isShown && !button.isMoving)
        try leave(opened)
        #expect(opened.numbers.buttons.isEmpty && !button.isMoving && button.layer.superlayer == nil)
    }

    @Test("The lane of the breakpoints brings no button and takes no click")
    func lane() async throws {
        let folder = try ProjectFolder()
        let opened = try await open(in: folder)
        let lane   = LineNumbers.breakpointLane
        for x in [0, lane.upperBound / 2, lane.upperBound - 0.5] {
            try point(3, x: x, in: opened)
            #expect(opened.numbers.buttons.isEmpty)
        }
        try point(3, x: lane.upperBound, in: opened)
        #expect(opened.numbers.buttons[2] != nil)
        // Not even while there is a button.
        let point = CGPoint(x: lane.upperBound - 1, y: 2.5 * Self.line)
        #expect(opened.numbers.hitTest(opened.numbers.superview?.convert(point, from: opened.surface.canvas) ?? .zero) == nil)
        // The bars are in it, and leave most of it free.
        #expect(LineNumbers.barPlace >= lane.lowerBound && LineNumbers.barPlace + LineNumbers.barWidth <= lane.upperBound)
    }

    @Test("The button stays right of the lane with the font at any size there is", arguments: [9, 11, 13, 18, 24])
    func fits(size: Int) async throws {
        let folder  = try ProjectFolder()
        let (surface, numbers) = try await open(in: folder)
        surface.show(EditorStyle(theme: .graphite, appearance: .light, typography: EditorTypography(size: size)), isEditable: true)
        window.layoutIfNeeded()
        let line = try #require(surface.frame(of: 2..<3))
        numbers.mouseMoved(with: try mouse(.mouseMoved, at: CGPoint(x: numbers.frame.width - 18, y: line.midY), in: surface))
        let glass = try #require(numbers.buttons[2]?.layer.sublayers?.last)
        #expect(glass.position.x - LineButton.side / 2 >= LineNumbers.breakpointLane.upperBound)
        #expect(glass.position.x + LineButton.side / 2 <= numbers.bounds.maxX)
        #expect(abs(glass.position.y - line.midY) < 1)
    }

    @Test("The + is read on its glass in every theme, in the line of the caret too", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) throws {
        let style   = EditorStyle(theme: theme, appearance: scheme, typography: .default)
        let palette = style.palette
        let fill    = try #require(style.glass.fill.resolved)
        let ink     = try #require(style.glass.ink.resolved)
        #expect(fill.opacity < 0.2)
        for ground in [palette.ground, palette.currentLine.over(palette.ground)] {
            let glass = fill.over(ground)
            #expect(ink.over(glass).contrast(with: glass) >= 4.5)
        }
    }
}
#endif
