#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("The next version")
struct UpdateModelTests {

    private let updater = FakeUpdater()

    private func makeModel(
        version : String = "0.0.2",
        history : URL? = nil,
        courtesy: Duration = .seconds(30),
        patience: Duration = .seconds(30),
        silence : Duration = .seconds(30)
    ) -> UpdateModel {
        UpdateModel(
            updater: updater, currentVersion: version, historyURL: history, courtesy: courtesy, patience: patience, silence: silence
        )
    }

    private func wait(for condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(condition())
    }

    @Test("From found to ready, one step at a time, with a badge from the first word")
    func wholeWay() {
        let model = makeModel()
        #expect(model.state == .idle)
        #expect(!model.showsBadge)

        model.check()
        #expect(updater.calls == [.check])
        updater.tell(.checking)
        #expect(model.state == .checking)

        updater.tell(.found(version: "0.0.3", size: 1000))
        #expect(model.state == .available(version: "0.0.3", size: 1000))
        #expect(model.showsBadge)
        #expect(model.isCardPresented)

        model.update()
        #expect(updater.calls == [.check, .proceed])
        updater.tell(.downloadStarted, .downloadExpects(1000), .downloadReceived(250))
        #expect(model.state == .downloading(progress: 0.25, received: 250, total: 1000))
        updater.tell(.downloadReceived(750), .verifying)
        #expect(model.state == .verifying)
        updater.tell(.ready)
        #expect(model.state == .readyToRestart(version: "0.0.3"))
    }

    @Test("A version Sparkle found by itself shows a badge and opens nothing")
    func scheduledCheck() {
        let model = makeModel()
        updater.tell(.found(version: "0.0.3", size: nil))
        #expect(model.showsBadge)
        #expect(!model.isCardPresented)
    }

    @Test("A server that is wrong about the size never gets past the end, or divides by nothing")
    func wrongSizes() {
        let model = makeModel()
        updater.tell(.downloadStarted, .downloadReceived(300))
        #expect(model.state == .downloading(progress: 0, received: 300, total: nil))
        updater.tell(.downloadExpects(0))
        #expect(model.state == .downloading(progress: 0, received: 300, total: nil))
        updater.tell(.downloadExpects(100))
        #expect(model.state == .downloading(progress: 1, received: 300, total: 100))
    }

    @Test("A download tells its speed after a moment, not once nothing comes in, and not once it is over")
    func speed() async throws {
        let model = makeModel(silence: .milliseconds(20))
        updater.tell(.downloadStarted, .downloadExpects(10_000), .downloadReceived(1000))
        #expect(model.downloadSpeed == nil)
        func more() async throws {
            try await Task.sleep(for: DownloadSpeed.interval + .milliseconds(10))
            updater.tell(.downloadReceived(1000))
            #expect(try #require(model.downloadSpeed) > 0)
        }
        try await more()
        try await wait { model.downloadSpeed == nil }
        try await more()
        updater.tell(.verifying)
        #expect(model.downloadSpeed == nil)
    }

    @Test("Nothing new is said for a moment in the toolbar, and stays said in Settings")
    func upToDate() async throws {
        let model = makeModel(courtesy: .milliseconds(20))
        model.check()
        updater.tell(.checking, .upToDate, .ended)
        #expect(model.state == .upToDate)
        #expect(model.showsBadge)
        try await wait { !model.showsBadge }
        #expect(model.state == .upToDate)
    }

    @Test("Later puts the card away and keeps the badge; there is no second check on top of an offer")
    func later() {
        let model = makeModel()
        updater.tell(.found(version: "0.0.3", size: nil))
        model.check()
        #expect(model.isCardPresented)
        #expect(updater.calls.isEmpty)
        model.later()
        #expect(!model.isCardPresented)
        #expect(model.showsBadge)
        #expect(updater.calls.isEmpty)
    }

    @Test("A download that is called off leaves nothing behind")
    func cancel() {
        let model = makeModel()
        updater.tell(.found(version: "0.0.3", size: nil), .downloadStarted)
        model.cancel()
        #expect(updater.calls == [.cancel])
        updater.tell(.ended)
        #expect(model.state == .idle)
        #expect(!model.showsBadge)
    }

    @Test("A failure stays to be read after the updater is done with it, and can be tried again")
    func failure() {
        let model = makeModel()
        updater.tell(.found(version: "0.0.3", size: nil), .downloadStarted, .failed(message: "No network."), .ended)
        #expect(model.state == .failed(message: "No network."))
        model.check()
        #expect(updater.calls == [.check])
    }

    @Test("A build without a key says so and asks nobody")
    func missingKey() {
        updater.problem = .missingKey
        let model = makeModel()
        model.start()
        #expect(model.problem == .missingKey)
        #expect(!model.showsBadge)
        model.check()
        #expect(model.state == .failed(message: UpdateError.missingKey.message))
        #expect(updater.calls == [.start])
        model.later()
        #expect(model.state == .idle)
    }

    @Test("Without an updater, as in tests, nothing ever begins")
    func noUpdater() {
        let model = UpdateModel()
        model.start()
        model.check()
        #expect(model.state == .idle)
        #expect(model.problem == nil)
    }

    @Test("A running turn is told of before the restart, and only then")
    func runningTurn() {
        let model = makeModel()
        #expect(model.restartWarning == nil)
        model.hasRunningTurn = { true }
        #expect(model.restartWarning?.contains("still working") == true)
    }

    @Test("Everything is saved and the window gone before the updater may quit the app")
    func restart() async throws {
        let model = makeModel()
        var steps: [String] = []
        model.prepareToRestart = {
            try? await Task.sleep(for: .milliseconds(30))
            #expect(updater.calls.isEmpty)
            steps.append("saved")
        }
        model.closeCurtain = {
            #expect(updater.calls.isEmpty)
            steps.append("closed")
        }
        await model.restart()
        #expect(steps.isEmpty, "Nothing is ready yet")

        updater.tell(.found(version: "0.0.3", size: nil), .ready)
        await model.restart()
        #expect(Set(steps) == ["saved", "closed"])
        #expect(updater.calls == [.proceed])
        #expect(model.isRestarting)
    }

    @Test("The window comes back when the restart fails, is called off or never comes", arguments: 0..<3)
    func restartThatStays(way: Int) async throws {
        let model = makeModel(patience: way == 2 ? .milliseconds(20) : .seconds(30))
        var opened = 0
        model.openCurtain = { opened += 1 }
        updater.tell(.found(version: "0.0.3", size: nil), .ready)
        await model.restart()
        switch way {
        case 0:  updater.tell(.failed(message: "Not allowed."), .ended)
        case 1:  updater.tell(.ended)
        default: try await wait { !model.isRestarting }
        }
        #expect(opened == 1)
        #expect(!model.isRestarting)
        #expect(model.showsBadge == (way != 1))
    }

    @Test("The news come once after an update, again if they were not closed, and a new install has none")
    func whatsNew() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CoCo-Updates-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "updates.json")

        let fresh = makeModel(version: "0.0.2", history: file)
        fresh.noteLaunch(isNewInstall: true)
        #expect(fresh.whatsNew == nil)

        let updated = makeModel(version: "0.0.3", history: file)
        updated.noteLaunch(isNewInstall: false)
        #expect(updated.whatsNew?.version == "0.0.3")
        #expect(updated.isArriving)

        let again = makeModel(version: "0.0.3", history: file)
        again.noteLaunch(isNewInstall: false)
        #expect(again.whatsNew != nil)
        again.dismissWhatsNew()
        #expect(again.whatsNew == nil)

        let last = makeModel(version: "0.0.3", history: file)
        last.noteLaunch(isNewInstall: false)
        #expect(last.whatsNew == nil)
        #expect(!last.isArriving)
    }
}
#endif
