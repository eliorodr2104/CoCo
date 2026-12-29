#if os(macOS)
import Testing
@testable import CoCo

@Suite("ACP setup phase")
struct ACPSetupPhaseTests {

    private static let phases: [ACPSetupPhase] = [
        .ready, .installing, .switching, .tested(.checking), .tested(.connected), .tested(.signInRequired),
        .tested(.failed(message: "It broke.")), .failed(message: "npm was not found", fix: "brew install node"),
    ]

    private func plan(installed: String? = nil, update: String? = nil) throws -> ACPAdapterPlan {
        let adapter = try #require(ACPAdapterRecommendation.recommendation(for: .claudeCode))
        return ACPAdapterPlan(adapter: adapter, installed: installed, update: update.flatMap(ACPAdapterVersion.init))
    }

    @Test("It goes from installing to switching to verifying to what came of it, one step after another")
    func steps() throws {
        let plan = try plan()
        let done = Self.phases.map { $0.steps(for: plan).prefix { $0.state == .done }.count }
        #expect(done == [0, 0, 1, 2, 3, 2, 2, 0])
        #expect(Self.phases.filter(\.isBusy) == [.installing, .switching, .tested(.checking)])
        #expect(Self.phases.map { $0.title(for: plan) }.prefix(5) == [
            "npm runs only when you click Install & Connect", "Installing adapter…", "Switching to ACP…", "Verifying connection…",
            "Connected and signed in",
        ])
    }

    @Test("What went wrong is told on one line, with the command for it, and all that was said behind it")
    func problems() throws {
        let plan = try plan()
        #expect(ACPSetupPhase.tested(.signInRequired).command(for: plan) == "claude")

        let broken = ACPSetupPhase.tested(.failed(message: "Error: It broke.\n    at x"))
        #expect(broken.title(for: plan) == "It broke")
        #expect(broken.output == "Error: It broke.\n    at x")

        let missing = ACPSetupPhase.failed(message: "npm was not found", fix: "brew install node")
        #expect(missing.title(for: plan) == "npm was not found")
        #expect(missing.output == nil)
        #expect(missing.command(for: plan) == "brew install node")
        #expect(missing.badge == .failed)
    }

    @Test("An update names the version in its button and in its command, and an install takes the newest")
    func plans() throws {
        let install = try plan()
        #expect(install.command == "npm install -g @agentclientprotocol/claude-agent-acp")
        #expect(install.version == "Latest")
        #expect(install.actionTitle == "Install & Connect")

        let update = try plan(installed: "1.2.2", update: "1.2.3")
        #expect(update.command == "npm install -g @agentclientprotocol/claude-agent-acp@1.2.3")
        #expect(update.version == "1.2.2 → 1.2.3")
        #expect(update.actionTitle == "Update to 1.2.3")
        // It is on ACP already.
        #expect(ACPSetupPhase.ready.steps(for: install).map(\.title) == ["Install", "Switch to ACP", "Verify"])
        #expect(ACPSetupPhase.ready.steps(for: update).map(\.title) == ["Update", "Restart", "Verify"])
        #expect(ACPSetupPhase.switching.title(for: update) == "Restarting Claude…")
    }

    @Test("No words have an em dash")
    func dashes() throws {
        for plan in [try plan(), try plan(installed: "1.0.0", update: "1.0.1")] {
            let words = [plan.title, plan.summary, plan.actionTitle, plan.version]
                + Self.phases.flatMap { [$0.title(for: plan)] + $0.steps(for: plan).map(\.title) }
            #expect(words.filter { $0.contains("\u{2014}") }.isEmpty)
        }
    }
}
#endif
