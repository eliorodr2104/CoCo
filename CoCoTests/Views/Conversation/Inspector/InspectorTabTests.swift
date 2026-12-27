#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct InspectorTabTests {

    private let first  = UUID()
    private let second = UUID()

    @Test("The project's parts come first, and the terminals after them as they were docked")
    func order() {
        let parts: [InspectorTab] = [.section(.changes), .section(.commits), .section(.worktrees)]
        #expect(InspectorTab.all(sections: [], terminals: []).isEmpty)
        #expect(InspectorTab.all(sections: GitSection.allCases, terminals: [second, first]) == parts + [.terminal(second), .terminal(first)])
    }

    @Test("A terminal is chosen only while it is docked, and nothing only when nothing is open")
    func chosen() {
        #expect(InspectorTab.chosen(section: .commits, terminal: nil, among: [first]) == .section(.commits))
        #expect(InspectorTab.chosen(section: .commits, terminal: first, among: [second, first]) == .terminal(first))
        #expect(InspectorTab.chosen(section: .commits, terminal: first, among: [second]) == .section(.commits))
        #expect(InspectorTab.chosen(section: nil, terminal: nil, among: [second, first]) == .terminal(second))
        #expect(InspectorTab.chosen(section: nil, terminal: first, among: []) == nil)
    }

    @Test("What is beside the middle of the window comes first, and is chosen when it is asked for or nothing else is there")
    func beside() {
        #expect(InspectorTab.all(beside: .chat, sections: [.commits], terminals: [first]) == [.chat, .section(.commits), .terminal(first)])
        #expect(InspectorTab.chosen(beside: .chat, showsBeside: true, section: .commits, terminal: first, among: [first]) == .chat)
        #expect(InspectorTab.chosen(beside: .chat, showsBeside: false, section: .commits, terminal: first, among: [first]) == .terminal(first))
        #expect(InspectorTab.chosen(beside: .file, showsBeside: false, section: .commits, terminal: nil, among: [first]) == .section(.commits))
        #expect(InspectorTab.chosen(beside: .chat, showsBeside: false, section: nil, terminal: nil, among: [first]) == .chat)
        // Asked for, and gone meanwhile.
        #expect(InspectorTab.chosen(beside: nil, showsBeside: true, section: .commits, terminal: nil, among: []) == .section(.commits))
    }

    @Test("A terminal is gone once it was docked and is not, not before it is docked nor for another one")
    func gone() {
        #expect(InspectorTab.isGone(first, from: [first, second], to: [second]))
        #expect(!InspectorTab.isGone(first, from: [first, second], to: [first]))
        #expect(!InspectorTab.isGone(first, from: [], to: [second]))
        #expect(!InspectorTab.isGone(nil, from: [first], to: []))
    }

    @Test("Only a shell that runs is asked about before it is closed", arguments: [
        (TerminalSessionState.idle, false),
        (.running(pid: 1), true),
        (.running(pid: nil), true),
        (.exited(code: 0), false),
        (.exited(code: 1), false),
        (.failed("No folder"), false),
    ])
    func closing(state: TerminalSessionState, asks: Bool) {
        #expect(InspectorTab.asksBeforeClosing(state) == asks)
    }

    @Test("A terminal without a name still has one")
    func names() {
        #expect(InspectorTabItem.name(of: " \n") == "Terminal")
        #expect(InspectorTabItem.name(of: " npm run dev ") == "npm run dev")
    }
}
#endif
