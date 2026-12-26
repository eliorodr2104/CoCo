#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct AgentInteractionBubbleViewTests {

    private static let command = AgentInteraction.Kind.permission(
        requestID: 1, toolKind: .execute, toolTitle: "git push origin main", detail: "Pushes to the remote.",
        options: [
            ProviderPermissionOption(optionID: "allow", name: "Allow", kind: .allowOnce),
            ProviderPermissionOption(optionID: "reject", name: "Reject", kind: .rejectOnce),
        ]
    )

    private static func question(multiple: Bool, other: Bool) -> AgentInteraction.Kind {
        .question(
            prompt: "Which one?", detail: nil,
            options: [.init(id: "a", label: "First", detail: "The first of them"), .init(id: "b", label: "Second")],
            allowsMultipleSelection: multiple, allowsOther: other
        )
    }

    private func height(_ kind: AgentInteraction.Kind, _ resolution: AgentInteraction.Resolution?, width: CGFloat) -> CGFloat {
        let card = AgentInteractionBubbleView(interaction: AgentInteraction(kind: kind, resolution: resolution), style: TranscriptStyle()) { _ in }
        let host = NSHostingView(rootView: card.frame(width: width))
        host.frame = NSRect(x: 0, y: 0, width: width, height: 1000)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    @Test(arguments: [360, 700] as [CGFloat])
    func anAnswerLeavesTheCardAsHighAsItWas(width: CGFloat) {
        let asked = height(Self.command, nil, width: width)
        for answer in [.approved(optionID: "allow", label: "Allow"), .denied(optionID: "reject", label: "Reject"), .cancelled] as [AgentInteraction.Resolution] {
            #expect(height(Self.command, answer, width: width) == asked)
        }
        for multiple in [false, true] {
            for other in [false, true] {
                let kind  = Self.question(multiple: multiple, other: other)
                let asked = height(kind, nil, width: width)
                #expect(height(kind, .cancelled, width: width) == asked)
                #expect(height(kind, .answered(optionIDs: ["a"], labels: ["First"], otherText: nil), width: width) == asked)
                #expect(height(kind, .answered(optionIDs: [], labels: [], otherText: "Another"), width: width) == asked)
            }
        }
    }

    @Test("What was written is as easy to read once it is sent", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func readsTheWrittenAnswer(appearance: NSAppearance.Name) async throws {
        var place = CGRect.null
        let card  = AgentInteractionBubbleView(
            interaction: AgentInteraction(
                kind      : Self.question(multiple: true, other: true),
                resolution: .answered(optionIDs: ["a"], labels: ["First"], otherText: "On read, and once a week")
            ),
            style      : TranscriptStyle(),
            onAction   : { _ in },
            onPlacePart: { if $0.id == "other" { place = $0.frame } }
        )
        let host   = NSHostingView(rootView: card.frame(width: 500))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance  = NSAppearance(named: appearance)
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))

        let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / host.bounds.width
        func luminance(_ x: Int, _ y: Int) throws -> CGFloat {
            let color = try #require(picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            func linear(_ part: CGFloat) -> CGFloat { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }
        // The words, and a place in the field with none.
        let ground = try luminance(Int((place.maxX - 20) * scale), Int(place.midY * scale))
        let words  = CGRect(x: (place.minX + 14) * scale, y: (place.minY + 8) * scale, width: 100 * scale, height: 15 * scale).integral
        var best: CGFloat = 1
        for x in Int(words.minX) ..< Int(words.maxX) {
            for y in Int(words.minY) ..< Int(words.maxY) {
                let ink = try luminance(x, y)
                best = max(best, (max(ink, ground) + 0.05) / (min(ink, ground) + 0.05))
            }
        }
        #expect(best >= 4.5)
    }

    @Test("The main button allows once, wherever the agent puts what allows for good")
    func mainButtonAllowsOnce() {
        func main(_ options: [ProviderPermissionOption]) -> String? {
            AgentInteraction(kind: .permission(requestID: 1, toolKind: .edit, toolTitle: "Edit", detail: nil, options: options)).primaryOption?.optionID
        }
        let always = ProviderPermissionOption(optionID: "always", name: "Allow for this session", kind: .allowAlways)
        let once   = ProviderPermissionOption(optionID: "once", name: "Allow", kind: .allowOnce)
        #expect(main([always, once]) == "once")
        #expect(main([always]) == nil)
    }

    @Test(arguments: [360, 700] as [CGFloat])
    func offeringToRememberDoesNotChangeTheHeight(width: CGFloat) {
        var card = AgentInteraction(kind: Self.command)
        card.canRemember = true
        let host = NSHostingView(rootView: AgentInteractionBubbleView(interaction: card, style: TranscriptStyle()) { _ in }.frame(width: width))
        host.frame = NSRect(x: 0, y: 0, width: width, height: 1000)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height == height(Self.command, nil, width: width))
    }

    /// A question in a window of its own, which the keyboard is given to as the transcript gives it.
    private final class Asked {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        let host  : NSHostingView<InteractionCard>
        var actions: [AgentInteractionAction] = []
        /// Where the words that can be taken are, from the card's top.
        var parts  : [String: CGRect] = [:]

        init(_ kind: AgentInteraction.Kind, _ resolution: AgentInteraction.Resolution? = nil) {
            var act: (AgentInteractionAction) -> Void = { _ in }
            var place: (InteractionPart) -> Void = { _ in }
            host = NSHostingView(rootView: InteractionCard(bubble: AgentInteractionBubbleView(
                interaction: AgentInteraction(kind: kind, resolution: resolution), style: TranscriptStyle(),
                onAction   : { act($0) }, onPlacePart: { place($0) }
            )))
            window.isReleasedWhenClosed = false
            window.contentView = host
            act   = { [unowned self] in actions.append($0) }
            place = { [unowned self] in parts[$0.id] = $0.frame }
        }

        /// `point` from the top left corner of the card.
        func click(_ point: CGPoint) async throws {
            // Off every screen: controls take no press in a window that is not in one's sight.
            window.setFrameOrigin(NSPoint(x: -9_000, y: -9_000))
            window.orderBack(nil)
            // The card is in the middle of a window higher than it is.
            let top  = (host.bounds.height - host.fittingSize.height) / 2
            let spot = host.convert(CGPoint(x: point.x, y: host.isFlipped ? top + point.y : host.bounds.height - top - point.y), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: spot, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )))
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        func open() async throws {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            host.takeKeyboard()
            try await Task.sleep(for: .milliseconds(50))
        }

        func press(_ code: UInt16, _ characters: String) async throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try #require(NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                    isARepeat: false, keyCode: code
                ))
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        func down() async throws { try await press(125, "\u{F701}") }
        func space() async throws { try await press(49, " ") }
        func enter() async throws { try await press(36, "\r") }
        func escape() async throws { try await press(53, "\u{1B}") }

        var submitted: [[String]] {
            actions.compactMap { if case .submitQuestion(_, let ids, _) = $0 { ids } else { nil } }
        }
    }

    @Test("The keyboard alone answers a question")
    func answersWithTheKeyboard() async throws {
        let one = Asked(Self.question(multiple: false, other: true))
        try await one.open()
        try await one.down()
        try await one.enter()
        #expect(one.submitted == [["b"]])

        let first = Asked(Self.question(multiple: false, other: false))
        try await first.open()
        try await first.enter()
        #expect(first.submitted == [["a"]])

        let many = Asked(Self.question(multiple: true, other: true))
        try await many.open()
        try await many.space()
        try await many.down()
        try await many.space()
        try await many.enter()
        #expect(many.submitted == [["a", "b"]])
    }

    @Test("Escape skips a question, from an answer and from the field")
    func skipsWithTheKeyboard() async throws {
        for steps in [0, 2] {
            let asked = Asked(Self.question(multiple: false, other: true))
            try await asked.open()
            for _ in 0 ..< steps { try await asked.down() }
            try await asked.escape()
            #expect(asked.actions.count == 1)
            guard case .cancel = asked.actions.first else {
                Issue.record("Escape did not skip after \(steps) steps")
                continue
            }
        }
    }

    @Test("An answered card folds from its header and from what is empty in it, and its words stay as they are")
    func foldsFromAnywhereEmpty() async throws {
        for (kind, resolution, bottom) in [
            (Self.question(multiple: true, other: false), .answered(optionIDs: ["a"], labels: ["First"], otherText: nil), "option.1"),
            (Self.command, .approved(optionID: "allow", label: "Allow"), "detail"),
        ] as [(AgentInteraction.Kind, AgentInteraction.Resolution, String)] {
            let card = Asked(kind, resolution)
            defer { card.window.close() }
            card.host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            let prompt = try #require(card.parts["prompt"])
            let last   = try #require(card.parts[bottom])

            // The header's words and its middle, the edge beside the prompt, and the line of the outcome.
            for (index, point) in [
                CGPoint(x: 60, y: 24), CGPoint(x: 250, y: 24), CGPoint(x: 6, y: prompt.midY), CGPoint(x: 120, y: last.maxY + 20), CGPoint(x: 460, y: last.maxY + 22),
            ].enumerated() {
                try await card.click(point)
                #expect(card.actions.count == index + 1, "\(point)")
            }
            #expect(card.actions.allSatisfy { if case .toggleCollapse = $0 { true } else { false } })

            for part in [prompt, last] {
                try await card.click(CGPoint(x: part.minX + 20, y: part.midY))
                #expect(card.actions.count == 5)
            }
        }
    }

    @Test("A card that waits for an answer does not fold")
    func waitsUnfolded() async throws {
        let card = Asked(Self.command)
        defer { card.window.close() }
        card.host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        try await card.click(CGPoint(x: 250, y: 24))
        try await card.click(CGPoint(x: 6, y: 60))
        #expect(card.actions.isEmpty)
    }

    @Test("What is written takes the place of a single choice")
    func writtenAnswerIsTheOnlyOne() async throws {
        let asked = Asked(Self.question(multiple: false, other: true))
        try await asked.open()
        try await asked.down()
        try await asked.down()
        try await asked.press(7, "x")
        try await asked.enter()
        guard case .submitQuestion(_, let ids, let other) = asked.actions.first else {
            Issue.record("Nothing was submitted")
            return
        }
        #expect(ids.isEmpty)
        #expect(other == "x")
    }
}
#endif
