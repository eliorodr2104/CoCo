#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Links in a message", .serialized)
struct TranscriptLinksTests {

    enum Route: CaseIterable {
        case pointer
        case keyboard
        case voiceOver
    }

    /// Opens nothing, and tells what it was asked to.
    private final class Recorder: WorkspaceOpening {

        private(set) var opened: [String] = []
        let reducesMotion = true

        func open(_ url: URL) -> Bool {
            opened.append(url.isFileURL ? url.lastPathComponent : url.absoluteString)
            return true
        }

        func icon(forFile path: String) -> NSImage { NSImage() }
    }

    private static let comment = MessageQuote(
        id  : UUID(),
        on  : "let answer = 42",
        at  : CodeAnchor(path: "Sources/App.swift", lines: 1...1, baseHash: ""),
        note: "Why?"
    )

    private static let web = ["https://example.com/docs", "http://example.com", "mailto:someone@example.com"]

    private let project  = try? ProjectFolder(["Sources/App.swift": "let answer = 42\n"])
    private let recorder = Recorder()

    /// A message with a link to a file and one to each kind of address, in a window that is never shown.
    private func open() async throws -> (controller: TranscriptController, window: NSWindow) {
        let source = InMemoryConversationSource()
        let chat   = UUID()
        await source.appendMessage(
            in      : chat,
            authorID: UUID(),
            text    : "It is in [App.swift](Sources/App.swift:12:3), and in " + Self.web.map { "[a page](\($0))" }.joined(separator: " or ")
        )
        await source.appendMessage(in: chat, authorID: nil, text: "", quotes: [
            MessageQuote(messageID: UUID(), authorID: nil, text: "A passage", note: "And this"),
            Self.comment,
        ])
        let controller = TranscriptController(source: source, workspace: recorder)
        let window     = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        let folder = try #require(project?.root)
        controller.workingDirectory = { folder }
        controller.open(chat)
        await controller.settle()
        return (controller, window)
    }

    private func cell(of index: Int, in controller: TranscriptController) throws -> TranscriptCell {
        try #require(controller.collectionView.item(at: IndexPath(item: index, section: 0)) as? TranscriptCell)
    }

    private func follow(
        _ destination : String,
        by route      : Route,
        in controller : TranscriptController
    ) throws {
        let index = try #require(controller.rows.firstIndex { $0.item.messageID != nil })
        let link  = try #require(try cell(of: index, in: controller).rowView.links.first { link in
            if case .openLink(destination, _, _) = link.action { true } else { false }
        })
        try take(link.action, at: try #require(link.frames.first), of: index, by: route, in: controller)
    }

    /// Does what a place in a row offers as a person does, each in their own way.
    private func take(
        _ meant       : RowAction,
        at frame      : CGRect,
        of index      : Int,
        by route      : Route,
        in controller : TranscriptController
    ) throws {
        let window = try #require(controller.scrollView.window)
        let cell   = try cell(of: index, in: controller)
        switch route {
        case .pointer:
            let spot = cell.rowView.convert(CGPoint(x: frame.midX, y: frame.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: spot, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ))
                let hit = try #require(window.contentView?.hitTest(spot))
                if type == .leftMouseDown { hit.mouseDown(with: event) } else { hit.mouseUp(with: event) }
            }
        case .keyboard:
            controller.focus(controller.rows[index].item.id)
            for _ in 0..<20 where controller.focusedAction?.action != meant { try press(124, in: controller) }
            try press(36, in: controller)
        case .voiceOver:
            let row    = controller.rows[index]
            let name   = TranscriptWording.action(meant, in: row.text, quotes: row.item.quotes)
            let action = try #require(cell.rowView.accessibilityCustomActions()?.first { $0.name == name })
            #expect(action.handler?() == true)
        }
    }

    private func press(_ code: UInt16, in controller: TranscriptController) throws {
        controller.collectionView.keyDown(with: try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        )))
    }

    @Test("A file is shown in CoCo, on its line, and an address by the system", arguments: Route.allCases)
    func leads(route: Route) async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        var shown: [String] = []
        controller.onOpenFile = { file, line, column in
            shown.append("\(file.lastPathComponent):\(line ?? 0):\(column ?? 0)")
            return true
        }

        try follow("Sources/App.swift:12:3", by: route, in: controller)
        #expect(shown == ["App.swift:12:3"] && recorder.opened.isEmpty)

        for address in Self.web { try follow(address, by: route, in: controller) }
        #expect(shown.count == 1 && recorder.opened == Self.web)
    }

    @Test("A comment leads to its lines, and any other quote to its message", arguments: Route.allCases)
    func leadsToLines(route: Route) async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        var shown: [MessageQuote] = []
        controller.onOpenComment = { shown.append($0) }
        let index  = try #require(controller.rows.lastIndex { !$0.item.quotes.isEmpty })
        let quotes = controller.rows[index].geometry.quotes
        try take(.openQuote(index: 1), at: quotes[1].band, of: index, by: route, in: controller)
        #expect(shown == [Self.comment])

        try take(.openQuote(index: 0), at: quotes[0].band, of: index, by: route, in: controller)
        await controller.settle()
        #expect(shown.count == 1 && controller.problem == "That message is no longer in this conversation.")
    }

    @Test("A file nobody shows is left to its own app")
    func leaves() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        controller.onOpenFile = { _, _, _ in false }
        try follow("Sources/App.swift:12:3", by: .pointer, in: controller)
        #expect(recorder.opened == ["App.swift"])
    }
}
#endif
