#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// Markers made up in a folder of their own: none of this Mac's is looked at.
@Suite("Sign-in watcher", .timeLimit(.minutes(1)))
final class ProviderAuthWatcherTests {

    /// Everything a watcher told, as it came.
    private final class Log: Sendable {

        private let all = Mutex<[ProviderAuthReading]>([])

        var readings: [ProviderAuthReading] { all.withLock { $0 } }

        init(_ watcher: ProviderAuthWatcher) {
            Task { [weak self, readings = watcher.readings] in
                for await reading in readings { self?.all.withLock { $0.append(reading) } }
            }
        }

        func forget() {
            all.withLock { $0 = [] }
        }

        func wait(for count: Int) async -> [ProviderAuthReading] {
            let limit = ContinuousClock.now + .seconds(8)
            while readings.count < count, ContinuousClock.now < limit {
                try? await Task.sleep(for: .milliseconds(5))
            }
            return readings
        }
    }

    private static let window   = Duration.milliseconds(60)
    private static let cooldown = Duration.milliseconds(120)
    /// Longer than anything that was still to come.
    private static let silence  = Duration.milliseconds(400)
    /// Those whose sign-in no marker of these tests tells.
    private static let unmarked = Set(ModelProvider.allCases.filter { APIProfileKind(provider: $0) == nil && $0 != .codex })

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-auth-\(UUID().uuidString)", directoryHint: .isDirectory)
    private var marker: URL { folder.appending(path: "auth.json") }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// One that has its marker in sight, with what it tells from now on.
    private func watched() async throws -> (watcher: ProviderAuthWatcher, log: Log) {
        let watcher = ProviderAuthWatcher(
            markers : [ProviderAuthMarker(provider: .codex, url: marker)],
            window  : Self.window,
            cooldown: Self.cooldown
        )
        let log = Log(watcher)
        watcher.note(.windowBecameKey)
        try #require(await log.wait(for: 1) == [ProviderAuthReading()])
        log.forget()
        try await Task.sleep(for: Self.cooldown)
        return (watcher, log)
    }

    // MARK: - Events

    @Test("With nothing happening there is nothing to tell, however long it is waited for")
    func quiet() async throws {
        try Data().write(to: marker)
        let (watcher, log) = try await watched()
        defer { withExtendedLifetime(watcher) {} }
        try await Task.sleep(for: Self.silence)
        #expect(log.readings.isEmpty)
    }

    @Test("Many events together are one reading, and those that come soon after it are one more, not sooner than the pause")
    func coalesces() async throws {
        let (watcher, log) = try await watched()
        let start   = ContinuousClock.now
        for _ in 0 ..< 50 {
            watcher.note(.windowBecameKey)
            watcher.note(.terminalClosed)
        }
        #expect(await log.wait(for: 1).count == 1)
        #expect(ContinuousClock.now - start >= Self.window)

        for _ in 0 ..< 50 { watcher.note(.refreshed) }
        #expect(await log.wait(for: 2).count == 2)
        #expect(ContinuousClock.now - start >= Self.window + Self.cooldown)
        try await Task.sleep(for: Self.silence)
        #expect(log.readings.count == 2)
    }

    @Test("A window that is back has everything looked at, and says nothing of who is signed in")
    func window() async throws {
        let (watcher, log) = try await watched()
        watcher.note(.windowBecameKey)
        #expect(await log.wait(for: 1) == [ProviderAuthReading()])
    }

    @Test("After Settings, a terminal or a refresh, whoever keeps no file may be signed in", arguments: [ProviderAuthEvent.leftSettings, .terminalClosed, .refreshed])
    func unmarked(event: ProviderAuthEvent) async throws {
        try Data().write(to: marker)
        let (watcher, log) = try await watched()
        watcher.note(event)
        // Codex has its file, which is as it was.
        #expect(await log.wait(for: 1) == [ProviderAuthReading(signedIn: Self.unmarked)])
    }

    @Test("What a chat learned counts, and the last word on an agent is the one that is told")
    func chats() async throws {
        let (watcher, log) = try await watched()
        watcher.note(.answered(.mistral))
        watcher.note(.signInRequired(.claudeCode))
        watcher.note(.signInRequired(.mistral))
        #expect(await log.wait(for: 1) == [ProviderAuthReading(signedOut: [.claudeCode, .mistral])])
        watcher.note(.answered(.claudeCode))
        #expect(await log.wait(for: 2).last == ProviderAuthReading(signedIn: [.claudeCode]))
    }

    // MARK: - Markers

    @Test("A marker that comes, changes, is replaced or goes is told, each time by the system alone")
    func markers() async throws {
        let (watcher, log) = try await watched()
        let isIn    = ProviderAuthReading(signedIn: [.codex])

        try Data("a".utf8).write(to: marker)
        #expect(await log.wait(for: 1) == [isIn])

        try await Task.sleep(for: Self.cooldown)
        let handle = try FileHandle(forWritingTo: marker)
        try handle.write(contentsOf: Data("bb".utf8))
        try handle.close()
        #expect(await log.wait(for: 2) == [isIn, isIn])

        try await Task.sleep(for: Self.cooldown)
        try Data("c".utf8).write(to: marker, options: .atomic)
        #expect(await log.wait(for: 3) == [isIn, isIn, isIn])

        try await Task.sleep(for: Self.cooldown)
        try FileManager.default.removeItem(at: marker)
        #expect(await log.wait(for: 4).last == ProviderAuthReading(signedOut: [.codex]))

        // Known to use a file, it is signed out for as long as there is none.
        watcher.note(.terminalClosed)
        #expect(await log.wait(for: 5).last == ProviderAuthReading(signedIn: Self.unmarked))

        try Data("d".utf8).write(to: marker)
        #expect(await log.wait(for: 6).last == isIn)
    }

    @Test("Nothing is read: a marker nobody may read is followed as any other")
    func unreadable() async throws {
        try Data("secret".utf8).write(to: marker)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: marker.path())
        #expect(throws: (any Error).self) { try Data(contentsOf: marker) }

        let (watcher, log) = try await watched()
        watcher.note(.terminalClosed)
        // It was seen, so it is not among those that may keep their sign-in elsewhere.
        #expect(await log.wait(for: 1) == [ProviderAuthReading(signedIn: Self.unmarked)])
        try FileManager.default.removeItem(at: marker)
        #expect(await log.wait(for: 2).last == ProviderAuthReading(signedOut: [.codex]))
    }

    @Test("What else an agent writes in its folder is no news")
    func neighbours() async throws {
        let (watcher, log) = try await watched()
        defer { withExtendedLifetime(watcher) {} }
        for name in 0 ..< 5 { try Data().write(to: folder.appending(path: "session-\(name)")) }
        try await Task.sleep(for: Self.silence)
        #expect(log.readings.isEmpty)
    }

    @Test("What an agent did to its file before it refused is not taken for a sign-in, and what is done after is")
    func refused() async throws {
        try Data("a".utf8).write(to: marker)
        let (watcher, log) = try await watched()
        try Data("b".utf8).write(to: marker, options: .atomic)
        watcher.note(.signInRequired(.codex))
        #expect(await log.wait(for: 1) == [ProviderAuthReading(signedOut: [.codex])])

        try Data("c".utf8).write(to: marker, options: .atomic)
        #expect(await log.wait(for: 2).last == ProviderAuthReading(signedIn: [.codex]))
    }

    @Test("A folder that is not there yet is found with the next event")
    func missingFolder() async throws {
        try FileManager.default.removeItem(at: folder)
        let (watcher, log) = try await watched()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: marker)
        watcher.note(.windowBecameKey)
        #expect(await log.wait(for: 1) == [ProviderAuthReading(signedIn: [.codex])])
    }

    @Test("It goes with whoever has it")
    func ends() async throws {
        try Data().write(to: marker)
        weak var gone: ProviderAuthWatcher?
        do {
            let watcher = ProviderAuthWatcher(markers: [ProviderAuthMarker(provider: .codex, url: marker)])
            gone = watcher
            watcher.note(.windowBecameKey)
            for await _ in watcher.readings { break }
        }
        let limit = ContinuousClock.now + .seconds(8)
        while gone != nil, ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(5)) }
        #expect(gone == nil)
    }

    @Test("The markers of this Mac are under its home, one for each agent that has a file")
    func known() {
        let home    = URL(filePath: "/Users/nobody", directoryHint: .isDirectory)
        let markers = ProviderAuthMarker.known(in: home)
        #expect(markers.map(\.provider) == [.codex, .openCode, .kimi, .gemini])
        #expect(markers.allSatisfy { $0.url.path().hasPrefix("/Users/nobody/.") })
    }
}
#endif
