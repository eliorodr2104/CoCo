#if os(macOS)
import AppKit
import SwiftUI
import Testing
import Vision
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

    @Test("A model CLIProxyAPI carries is chosen among those of Codex, and the chat goes through CLIProxyAPI")
    func choosesACarriedModel() async throws {
        let composer = composer("plain")
        composer.offeredProviders      = [.codex, .cliProxy]
        composer.catalogues[.cliProxy] = [CLIProxyModel(id: "gpt-5.4").info]
        let window = try await show(composer)
        defer { window.close() }

        try await press(.down, in: window)
        try await press(.enter, in: window)
        #expect(composer.modelSelection == ModelSelection(provider: .cliProxy, model: "gpt-5.4"))
        #expect(!composer.isBrowsingModels)
    }

    @Test("An effort beside another provider chooses the model it is of, and not the effort of the chosen one", arguments: [false, true])
    func choosesABrowsedEffort(ofTheSecond: Bool) async throws {
        let composer = composer("deep")
        composer.offeredProviders = [.codex, .claudeCode]
        composer.showModels([
            ModelInfo(id: "opus", efforts: [.low, .medium, .max]), ModelInfo(id: "sonnet", efforts: [.low, .medium]),
        ], of: .claudeCode)
        let window = try await show(composer)
        defer { window.close() }

        try await press(.left, in: window)
        try await press(.down, in: window)
        try await press(.right, in: window)
        if ofTheSecond { try await press(.down, in: window) }
        try await press(.right, in: window)
        #expect(composer.modelSelection == ModelSelection(provider: .codex, model: "deep", effort: .low))
        try await press(.up, in: window)
        try await press(.enter, in: window)
        #expect(composer.modelSelection == ModelSelection(provider: .claudeCode, model: ofTheSecond ? "sonnet" : "opus", effort: .low))
        // It goes on from there, as with any model that was just chosen.
        #expect(composer.isBrowsingModels)
        try await press(.down, in: window)
        try await press(.enter, in: window)
        #expect(composer.modelSelection == ModelSelection(provider: .claudeCode, model: ofTheSecond ? "sonnet" : "opus", effort: .medium))
    }

    // MARK: - On its own

    /// What the picker is made of, to be changed while it is open.
    @Observable
    final class Stage {

        var sources: ComposerModelBrowser.Sources

        init(_ sources: ComposerModelBrowser.Sources) {
            self.sources = sources
        }
    }

    private struct StagedPicker: View {

        let stage: Stage

        var body: some View {
            ComposerModelPopover(sources: stage.sources, maxHeight: ComposerModelPopover.height, choose: { _, _ in }, close: {})
        }
    }

    private func open(_ stage: Stage) async throws -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: ComposerModelPopover.width, height: ComposerModelPopover.height),
            styleMask  : [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: StagedPicker(stage: stage))
        try await Task.sleep(for: .milliseconds(600))
        return window
    }

    private func shimmers(in view: NSView?) -> [ProviderShimmerView] {
        (view as? ProviderShimmerView).map { [$0] } ?? view?.subviews.flatMap { shimmers(in: $0) } ?? []
    }

    /// The lines of text that can be read in `view`.
    private func lines(in view: NSView) throws -> [String] {
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel       = .fast
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: try #require(picture.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    @Test("A light goes over the places of the models until they are there, and nothing is left of it then")
    func shimmers() async throws {
        let current = ModelSelection(provider: .codex, model: "")
        let stage   = Stage(.init(selection: current, offered: [.codex], catalogues: [:], waiting: [.codex]))
        let window  = try await open(stage)
        defer { window.close() }

        let places = shimmers(in: window.contentView)
        #expect(places.count == 4)
        #expect(places.allSatisfy { $0.isMoving == !MotionPreferences.reducesMotion })
        for place in places { place.updateSweep(reducesMotion: true) }
        #expect(places.allSatisfy { !$0.isMoving })
        for place in places { place.updateSweep(reducesMotion: false) }
        #expect(places.allSatisfy { $0.isMoving })

        stage.sources = .init(selection: current, offered: [.codex], catalogues: [.codex: [ModelInfo(id: "a", efforts: [])]])
        try await Task.sleep(for: .milliseconds(300))
        // The list may keep them for another time, but out of sight and still.
        #expect((places + shimmers(in: window.contentView)).allSatisfy { !$0.isMoving && ($0.window == nil || $0.isHiddenOrHasHiddenAncestor) })
    }

    @Test("The skeleton has the same light over the rail and the models")
    func skeletonShimmers() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ComposerModelSkeleton(tileCount: 3, railWidth: 52))
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(100))

        let places = shimmers(in: window.contentView)
        // Three tiles, the heading, and two lines for each of six models.
        #expect(places.count == 16)
        #expect(places.allSatisfy { $0.isMoving == !MotionPreferences.reducesMotion })
        #expect(Set(places.map { $0.enclosingScrollView?.frame.width }) == [460])
    }

    @Test("Another model than the one of the chat is not told in words, and what went wrong is")
    func warnsOnly() async throws {
        let stage = Stage(.init(
            selection      : ModelSelection(provider: .codex, model: "next-model"),
            offered        : [.codex],
            catalogues     : [.codex: [ModelInfo(id: "next-model", efforts: [])]],
            activeSelection: ModelSelection(provider: .codex, model: "active-model"),
            errors         : [.codex: "The agent did not answer."]
        ))
        let window = try await open(stage)
        defer { window.close() }

        let lines = try lines(in: try #require(window.contentView))
        #expect(lines.contains { $0.contains("next-model") }, "\(lines)")
        #expect(lines.contains { $0.contains("did not answer") }, "\(lines)")
        #expect(!lines.contains { $0.contains("Active") || $0.contains("Next:") || $0.contains("active-model") }, "\(lines)")
    }

    // MARK: - Layout

    /// Where the lists of the picker are in it, from the left: the rail, the models, and the efforts when there are any.
    private func columns(in window: NSWindow) throws -> [ClosedRange<CGFloat>] {
        func lists(in view: NSView) -> [NSScrollView] {
            view.subviews.flatMap { ($0 as? NSScrollView).map { [$0] } ?? lists(in: $0) }
        }
        let content = try #require(window.contentView)
        content.layoutSubtreeIfNeeded()
        return lists(in: content)
            .map { $0.convert($0.bounds, to: content) }
            .sorted { $0.minX < $1.minX }
            .map { $0.minX.rounded() ... $0.maxX.rounded() }
    }

    private func searchField(in view: NSView?) -> NSTextField? {
        (view as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? view?.subviews.lazy.compactMap { searchField(in: $0) }.first
    }

    @Test("The models take all the room there is, whenever the efforts beside them come and go")
    func fillsItsWidth() async throws {
        let width  = ComposerModelPopover.width
        let window = try await open(Stage(.init(
            selection : ModelSelection(provider: .antigravity, model: "neon", effort: .medium),
            offered   : [.antigravity, .codex, .claudeCode],
            catalogues: [
                .antigravity: [ModelInfo(id: "neon", title: "Gemini Neon", efforts: [.low, .medium, .high])],
                .codex      : [ModelInfo(id: "plain", efforts: [])],
                .claudeCode : [ModelInfo(id: "opus", efforts: [.low, .max])],
            ]
        )))
        defer { window.close() }
        // Nothing gives it the keyboard in a window of its own.
        let field = try #require(searchField(in: window.contentView))
        #expect(window.makeFirstResponder(field))
        try await Task.sleep(for: .milliseconds(200))

        // Eight points around the models, and around the efforts and their divider.
        let withEfforts = [0 ... 52, 60 ... width - 8 - ComposerEffortColumn.width - 8 - 1 - 8, width - 8 - ComposerEffortColumn.width ... width - 8]
        let without     = [0 ... 52, 60 ... width - 8]
        #expect(try columns(in: window) == withEfforts)

        // Over the rail to Codex, on to Claude, which has efforts too, and all the way back.
        try await press(.left, in: window)
        for (stroke, expected) in [(Stroke.down, without), (.down, withEfforts), (.up, without), (.up, withEfforts)] {
            try await press(stroke, in: window)
            try await Task.sleep(for: .milliseconds(400))
            #expect(try columns(in: window) == expected)
        }
        // There and back before the efforts have come to rest.
        for stroke in [Stroke.down, .up, .down] { try await press(stroke, in: window) }
        try await Task.sleep(for: .milliseconds(400))
        #expect(try columns(in: window) == without)
        // A search goes over all of them, with no efforts beside it.
        try await press(.up, in: window)
        try await press(.r, in: window)
        try await Task.sleep(for: .milliseconds(400))
        #expect(try columns(in: window) == without)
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
