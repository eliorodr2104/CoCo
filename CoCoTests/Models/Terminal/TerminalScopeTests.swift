import Foundation
import Testing
@testable import CoCo

@Suite("Terminal scope")
struct TerminalScopeTests {

    private let thread = UUID()

    @Test("One folder makes one scope, however its URL is written")
    func sameFolder() {
        let plain = TerminalScope(threadID: thread, workspaceURL: URL(filePath: "/tmp/a b", directoryHint: .notDirectory))
        let slash = TerminalScope(threadID: thread, workspaceURL: URL(filePath: "/tmp/a b", directoryHint: .isDirectory))
        let dots  = TerminalScope(threadID: thread, workspaceURL: URL(filePath: "/tmp/x/../a b"))
        #expect(plain == slash)
        #expect(plain == dots)
        #expect(plain.hashValue == slash.hashValue)
    }

    @Test("Chats, folders and no folder are kept apart")
    func different() {
        let scope = TerminalScope(threadID: thread, workspaceURL: URL(filePath: "/tmp/a"))
        #expect(scope != TerminalScope(threadID: UUID(), workspaceURL: URL(filePath: "/tmp/a")))
        #expect(scope != TerminalScope(threadID: thread, workspaceURL: URL(filePath: "/tmp/b")))
        #expect(scope != TerminalScope(threadID: thread))
    }
}
