#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Quitting")
struct AppDelegateTests {

    @Test("The app goes once everything is saved, or when that takes too long, and says so once", arguments: [true, false])
    func waitsForTheSave(ends: Bool) async throws {
        let delegate = AppDelegate()
        var replies: [Bool] = []
        var isSaved = false
        delegate.reply      = { replies.append($0) }
        delegate.timeout    = ends ? .seconds(30) : .milliseconds(100)
        delegate.beforeQuit = {
            try? await Task.sleep(for: ends ? .milliseconds(50) : .milliseconds(400))
            isSaved = true
        }

        #expect(delegate.applicationShouldTerminate(.shared) == .terminateLater)
        #expect(delegate.applicationShouldTerminate(.shared) == .terminateLater)
        #expect(replies.isEmpty)
        let deadline = ContinuousClock.now + .seconds(3)
        while replies.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(replies == [true])
        #expect(isSaved == ends)
        try await Task.sleep(for: .milliseconds(500))
        #expect(replies == [true])
    }

    @Test("Nothing to do before quitting, nothing to wait for; closing the window does not quit")
    func quitsAtOnce() {
        let delegate = AppDelegate()
        #expect(delegate.applicationShouldTerminate(.shared) == .terminateNow)
        #expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(.shared))
    }

    @Test("⌘N belongs to CoCo alone: no menu opens a second window, and ⌘W still closes the one there is")
    func windowCommands() {
        func items(of menu: NSMenu) -> [NSMenuItem] {
            menu.items + menu.items.compactMap(\.submenu).flatMap(items)
        }
        let all = NSApplication.shared.mainMenu.map(items) ?? []
        func titles(for key: String) -> [String] {
            all.filter { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == .command }.map(\.title)
        }
        #expect(titles(for: "n") == [])
        #expect(titles(for: "w") == ["Close"])
    }
}
#endif
