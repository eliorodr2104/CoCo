#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The picker in the composer, with real keys.
@MainActor
@Suite("Model picker")
struct ComposerModelPopoverTests {

    private enum Stroke: UInt16 {
        case down = 125, up = 126, left = 123, right = 124, enter = 36, space = 49, tab = 48, escape = 53, r = 15

        var characters: String {
            switch self {
                case .down  : "\u{F701}"
                case .up    : "\u{F700}"
                case .left  : "\u{F702}"
                case .right : "\u{F703}"
                case .enter : "\r"
                case .space : " "
                case .tab   : "\t"
                case .escape: "\u{1B}"
                case .r     : "r"
            }
        }
    }

    private func composer(_ model: String) -> ComposerViewModel {
        let composer = ComposerViewModel(recipient: "CoCo", modelSelection: ModelSelection(provider: .codex, model: model, effort: .low))
        composer.offeredProviders = [.codex]
        composer.showModels([ModelInfo(id: "deep", efforts: [.low, .high, .ultra]), ModelInfo(id: "plain", efforts: [])], of: .codex)
        return composer
    }

    private func show(_ composer: ComposerViewModel) async throws -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ConversationComposer(
            viewModel: composer, sendsWithCommandReturn: false, onSend: {}, onStop: {}, onAttach: { _ in }
        ).frame(maxHeight: .infinity, alignment: .bottom))
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        composer.isBrowsingModels = true
        try await Task.sleep(for: .milliseconds(600))
        return window
    }

    private func press(_ stroke: Stroke, with modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) async throws {
        let characters = stroke == .tab && modifiers == .shift ? "\u{19}" : stroke.characters
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            window.sendEvent(try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: stroke.rawValue
            )))
        }
        try await Task.sleep(for: .milliseconds(60))
    }

    @Test("An effort is chosen by key while the picker stays open, and Escape gives the keyboard back to the draft", arguments: [true, false])
    func choosesAnEffort(byArrows: Bool) async throws {
        let composer = composer("deep")
        let window   = try await show(composer)
        defer { window.close() }

        try await press(byArrows ? .right : .tab, in: window)
        try await press(.down, in: window)
        try await press(byArrows ? .enter : .space, in: window)
        #expect(composer.modelSelection == ModelSelection(provider: .codex, model: "deep", effort: .high))
        try await press(.down, in: window)
        try await press(byArrows ? .space : .enter, in: window)
        #expect(composer.modelSelection.effort == .ultra)
        #expect(composer.isBrowsingModels)

        // Back among the models, where a model with no efforts is all there is to choose.
        if byArrows { try await press(.left, in: window) } else { try await press(.tab, with: .shift, in: window) }
        try await press(.down, in: window)
        if byArrows {
            try await press(.enter, in: window)
            #expect(composer.modelSelection.model == "plain")
        } else {
            try await press(.escape, in: window)
            #expect(composer.modelSelection.model == "deep")
        }
        #expect(!composer.isBrowsingModels)
        try await Task.sleep(for: .milliseconds(200))
        #expect(window.firstResponder is NSTextView)
    }

    @Test("Without efforts the arrows stay on the models, and one that has them keeps the picker open")
    func withoutEfforts() async throws {
        let composer = composer("plain")
        let window   = try await show(composer)
        defer { window.close() }

        try await press(.right, in: window)
        try await press(.up, in: window)
        try await press(.enter, in: window)
        #expect(composer.modelSelection.model == "deep" && composer.isBrowsingModels)
        // What is chosen already settles it.
        try await press(.enter, in: window)
        #expect(!composer.isBrowsingModels)
    }

    @Test("Opening the picker asks for the models once, and Command R asks again")
    func asks() async throws {
        let composer = composer("deep")
        composer.invalidateLiveOptions(for: .codex)
        var asked: [ModelProvider] = []
        composer.onModelsWanted = { [weak composer] provider in
            asked.append(provider)
            composer?.showModels([ModelInfo(id: "deep", efforts: [.low])], of: provider)
        }
        let window = try await show(composer)
        defer { window.close() }
        #expect(asked == [.codex])
        _ = window.performKeyEquivalent(with: try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "r", charactersIgnoringModifiers: "r",
            isARepeat: false, keyCode: Stroke.r.rawValue
        )))
        try await Task.sleep(for: .milliseconds(60))
        #expect(asked == [.codex, .codex])
    }

    // MARK: - The light over the word

    /// Red, green and blue of the word's leading and trailing half, where it is drawn.
    private func halves(at progress: Double) throws -> [[Double]] {
        let renderer = ImageRenderer(content: Text(verbatim: "MMMMMM")
            .font(.system(size: 13, weight: .bold))
            .modifier(EffortSweep(quiet: .green, ink: .red, spark: .red, strength: 0, glow: 0, progress: progress))
            .padding(12))
        renderer.scale = 2
        let image  = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        return [0 ..< image.width / 2, image.width / 2 ..< image.width].map { columns in
            var sum = [0.0, 0, 0]
            for x in columns {
                for y in 0 ..< image.height {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let alpha = Double(color.alphaComponent)
                    sum[0] += Double(color.redComponent) * alpha
                    sum[1] += Double(color.greenComponent) * alpha
                    sum[2] += Double(color.blueComponent) * alpha
                }
            }
            return sum
        }
    }

    @Test("The light turns the word into its ink from the leading side, and is not there before and after")
    func sweeps() throws {
        let before = try halves(at: 0)
        #expect(before.allSatisfy { $0[1] > $0[0] })
        let after = try halves(at: 1)
        #expect(after.allSatisfy { $0[0] > $0[1] })

        let middle = try halves(at: 0.5)
        #expect(middle[0][0] > middle[0][1] && middle[1][1] > middle[1][0], "\(middle)")
        // Next to either end there is nothing to jump from.
        for (progress, rest) in [(0.001, before), (0.999, after)] {
            for (one, two) in zip(try halves(at: progress), rest) {
                #expect(zip(one, two).allSatisfy { abs($0 - $1) < 0.05 * (two.max() ?? 0) }, "\(progress): \(one) \(two)")
            }
        }
    }
}
#endif
