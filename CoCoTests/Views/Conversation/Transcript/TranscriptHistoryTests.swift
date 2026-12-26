#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("The commits an open Git line waits for", .serialized)
struct TranscriptHistoryTests {

    /// Reads that end when the test says so. The one commit of a folder is called after it.
    private final class Reads {

        private(set) var folders: [URL] = []
        private var waiting: [URL: [CheckedContinuation<Void, Never>]] = [:]

        func read(_ folder: URL) async -> GitHistory? {
            folders.append(folder)
            await withCheckedContinuation { waiting[folder, default: []].append($0) }
            return GitHistory([.init(hash: folder.lastPathComponent, parents: [], subject: "one", isHead: true)])
        }

        func finish(_ folder: URL) {
            waiting.removeValue(forKey: folder)?.forEach { $0.resume() }
        }
    }

    /// Where the chat works. An application of the transcript asks for it once.
    private final class Place {

        var folder       = TranscriptHistoryTests.old
        var applications = 0
        /// Done once, as the next application asks.
        var onAsk: (() -> Void)?

        func ask() -> URL {
            applications += 1
            onAsk.take()?()
            return folder
        }
    }

    private static let old = URL(filePath: "/work/old")
    private static let new = URL(filePath: "/work/new")

    private let source = InMemoryConversationSource()
    private let reads  = Reads()
    private let place  = Place()
    private let start  = Date(timeIntervalSince1970: 1_000_000)

    /// A chat with a `git pull` in each of its turns, in a window that is never shown.
    private func open(turns: Int = 1, opensToolSteps: Bool = false) async throws -> (controller: TranscriptController, window: NSWindow) {
        let chat  = UUID()
        let agent = UUID()
        for turn in 0 ..< turns {
            let date = start + Double(turn * 10)
            await source.appendMessage(in: chat, authorID: nil, text: "Pull", createdAt: date)
            await source.appendEvent(in: chat, authorID: agent, type: .executionStarted, timestamp: date + 1)
            await source.appendEvent(
                in: chat, authorID: agent, type: .toolCompleted, summary: "Ran git pull", detail: "Already up to date.", timestamp: date + 2
            )
            await source.appendMessage(in: chat, authorID: agent, text: "Nothing new.", createdAt: date + 3)
            await source.appendEvent(in: chat, authorID: agent, type: .executionCompleted, timestamp: date + 4)
        }

        let controller = TranscriptController(
            source   : source,
            workspace: SystemWorkspaceOpening(),
            style    : TranscriptStyle(opensToolSteps: opensToolSteps)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        controller.scrollView.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView?.addSubview(controller.scrollView)
        controller.workingDirectory = { [place] in place.ask() }
        controller.gitHistory       = { [reads] in await reads.read($0) }
        controller.open(chat)
        await controller.settle()
        try #require(lines(in: controller).count == turns)
        return (controller, window)
    }

    private func lines(in controller: TranscriptController) -> [TranscriptItem.ID] {
        controller.rows.filter { $0.item.disclosure != nil }.map(\.item.id)
    }

    /// The commits each line is drawn with, from the first line.
    private func commits(in controller: TranscriptController) -> [[String]] {
        controller.rows.compactMap { row in
            guard case .toolRun(let steps, _, _, _) = row.item.kind else { return nil }

            return steps.compactMap(\.graph).flatMap { $0.rows.map(\.commit.hash) }
        }
    }

    /// Ends the reads of `folder`, and waits for what comes of them.
    private func finish(_ folder: URL, in controller: TranscriptController) async throws {
        reads.finish(folder)
        try await Task.sleep(for: .milliseconds(50))
        await controller.settle()
    }

    // MARK: Closed

    @Test("A line closed before its commits are read forgets them, and reads again once opened")
    func closedWhileReading() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        let line = try #require(lines(in: controller).first)
        controller.toggle(line)
        await controller.settle()
        #expect(reads.folders == [Self.old] && controller.readingHistories.count == 1)

        controller.toggle(line)
        await controller.settle()
        #expect(controller.readingHistories.isEmpty)
        let applications = place.applications
        try await finish(Self.old, in: controller)
        #expect(controller.graphs.isEmpty)
        #expect(place.applications == applications)
        #expect(commits(in: controller) == [[]])

        controller.toggle(line)
        await controller.settle()
        #expect(reads.folders == [Self.old, Self.old])
        try await finish(Self.old, in: controller)
        #expect(commits(in: controller) == [["old"]])
    }

    @Test("A line closed as it is being opened reads nothing")
    func closedBeforeReading() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        let line = try #require(lines(in: controller).first)
        place.onAsk = { controller.toggle(line) }
        controller.toggle(line)
        await controller.settle()

        #expect(controller.rows.contains { $0.item.id == line && $0.item.disclosure == false })
        #expect(reads.folders.isEmpty && controller.readingHistories.isEmpty)
    }

    @Test("Lines closed by the setting forget what was being read for them")
    func closedBySetting() async throws {
        let (controller, window) = try await open(turns: 2, opensToolSteps: true)
        defer { window.close() }
        #expect(controller.readingHistories.count == 2)

        controller.style.opensToolSteps = false
        await controller.settle()
        let applications = place.applications
        try await finish(Self.old, in: controller)
        #expect(controller.graphs.isEmpty && controller.readingHistories.isEmpty)
        #expect(place.applications == applications)
    }

    @Test("Another chat opened meanwhile gets nothing of what was being read for the last")
    func leftWhileReading() async throws {
        let (controller, window) = try await open(opensToolSteps: true)
        defer { window.close() }
        #expect(controller.readingHistories.count == 1)

        controller.open(UUID())
        #expect(controller.readingHistories.isEmpty)
        await controller.settle()
        let applications = place.applications
        try await finish(Self.old, in: controller)
        #expect(controller.graphs.isEmpty)
        #expect(place.applications == applications)
    }

    // MARK: Another folder

    @Test("A line opened again in another folder shows that one's commits, whichever is read first", arguments: [true, false])
    func reopenedElsewhere(oldComesFirst: Bool) async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        let line = try #require(lines(in: controller).first)
        controller.toggle(line)
        await controller.settle()

        controller.toggle(line)
        place.folder = Self.new
        controller.toggle(line)
        await controller.settle()
        #expect(reads.folders == [Self.old, Self.new])

        try await finish(oldComesFirst ? Self.old : Self.new, in: controller)
        #expect(commits(in: controller) == [oldComesFirst ? [] : ["new"]])
        try await finish(oldComesFirst ? Self.new : Self.old, in: controller)
        #expect(commits(in: controller) == [["new"]])
        #expect(controller.readingHistories.isEmpty)
    }

    @Test("A line still waiting as the chat goes to another folder waits for that one's commits")
    func movedWhileReading() async throws {
        let (controller, window) = try await open()
        defer { window.close() }
        controller.toggle(try #require(lines(in: controller).first))
        await controller.settle()

        place.folder = Self.new
        controller.refresh()
        await controller.settle()
        #expect(reads.folders == [Self.old, Self.new])

        try await finish(Self.old, in: controller)
        #expect(commits(in: controller) == [[]])
        try await finish(Self.new, in: controller)
        #expect(commits(in: controller) == [["new"]])
    }

    // MARK: Many lines

    @Test("One late read brings its commits to every line at once")
    func manyLines() async throws {
        let (controller, window) = try await open(turns: 3, opensToolSteps: true)
        defer { window.close() }
        #expect(reads.folders == [Self.old] && controller.readingHistories.count == 3)
        #expect(commits(in: controller) == [[], [], []])
        try #require(controller.isAtBottom)

        let applications = place.applications
        try await finish(Self.old, in: controller)
        #expect(commits(in: controller) == [["old"], ["old"], ["old"]])
        #expect(place.applications == applications + 1)
        #expect(controller.isAtBottom)
    }
}
#endif
