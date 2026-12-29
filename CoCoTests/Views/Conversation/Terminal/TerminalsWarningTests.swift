#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("What is asked before terminals that run are ended")
struct TerminalsWarningTests {

    private nonisolated static let all: [TerminalsWarning] = [.quit, .restart, .deleteChat, .removeProject]

    @Test("Without a terminal that runs nothing is asked, and with some the answer counts", arguments: all)
    func asks(warning: TerminalsWarning) {
        var asked = 0
        for answer in [true, false] {
            let accepts: @MainActor (NSAlert) -> Bool = { _ in
                asked += 1
                return answer
            }
            #expect(warning.isAccepted(running: 0, ask: accepts))
            #expect(warning.isAccepted(running: 1, ask: accepts) == answer)
            #expect(warning.isAccepted(running: 3, ask: accepts) == answer)
        }
        #expect(asked == 4)
    }

    @Test("It says how many there are and what becomes of them, and Cancel is always there", arguments: all)
    func words(warning: TerminalsWarning) {
        let one  = warning.alert(for: 1)
        let some = warning.alert(for: 3)
        #expect(one.messageText == "1 terminal is still running")
        #expect(some.messageText == "3 terminals are still running")
        #expect(one.informativeText.hasSuffix("will end it."))
        #expect(some.informativeText.hasSuffix("will end them."))
        #expect(some.buttons.map(\.title) == [warning.action(for: 3), "Cancel"])
        // Escape.
        #expect(some.buttons.last?.keyEquivalent == "\u{1b}")
    }

    @Test("Each names what it goes on with")
    func actions() {
        #expect(TerminalsWarning.quit.action(for: 2) == "Quit")
        #expect(TerminalsWarning.restart.action(for: 1) == "Restart & End Terminal")
        #expect(TerminalsWarning.restart.action(for: 2) == "Restart & End Terminals")
        #expect(TerminalsWarning.deleteChat.action(for: 1) == "Delete Chat & Stop Terminal")
        #expect(TerminalsWarning.deleteChat.action(for: 2) == "Delete Chat & Stop Terminals")
        #expect(TerminalsWarning.removeProject.action(for: 1) == "Remove Project & Stop Terminal")
        #expect(TerminalsWarning.removeProject.action(for: 2) == "Remove Project & Stop Terminals")
    }

    @Test("Quitting stops at a no, with nothing saved or ended, and can be asked again")
    func quits() {
        let delegate = AppDelegate()
        var answer   = false
        var asked    = 0
        delegate.beforeQuit   = {}
        delegate.reply        = { _ in }
        delegate.confirmsQuit = {
            asked += 1
            return answer
        }
        #expect(delegate.applicationShouldTerminate(.shared) == .terminateCancel)
        answer = true
        #expect(delegate.applicationShouldTerminate(.shared) == .terminateLater)
        // On its way out it does not ask again.
        #expect(delegate.applicationShouldTerminate(.shared) == .terminateLater)
        #expect(asked == 2)
    }

    @Test("An update waits when the restart is refused, and nothing is ended", arguments: [true, false])
    func restarts(answer: Bool) async {
        let updater = FakeUpdater()
        let model   = UpdateModel(
            updater: updater, currentVersion: "0.0.2", historyURL: nil, courtesy: .seconds(30), patience: .milliseconds(10), silence: .seconds(30)
        )
        var isPrepared = false
        model.confirmsRestart  = { answer }
        model.prepareToRestart = { isPrepared = true }
        model.check()
        updater.tell(.found(version: "0.0.3", size: 1), .ready)
        #expect(model.state == .readyToRestart(version: "0.0.3"))

        await model.restart()
        #expect(isPrepared == answer)
        #expect(updater.calls == (answer ? [.check, .proceed] : [.check]))
        if !answer { #expect(model.state == .readyToRestart(version: "0.0.3") && !model.isRestarting) }
    }
}
#endif
