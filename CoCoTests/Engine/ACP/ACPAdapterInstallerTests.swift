#if os(macOS)
import Testing
@testable import CoCo

/// npm is not run here.
@Suite("ACP adapter installer")
struct ACPAdapterInstallerTests {

    @Test("The command shown is the one that is run, with the version when one is given")
    func command() throws {
        let adapter = try #require(ACPAdapterRecommendation.recommendation(for: .codex))
        #expect(adapter.installArguments(of: nil) == adapter.installArguments)
        #expect(adapter.installCommand(of: nil) == adapter.installCommand)

        let version = ACPAdapterVersion("1.2.3")
        #expect(adapter.installArguments(of: version) == ["install", "-g", "@agentclientprotocol/codex-acp@1.2.3"])
        #expect(adapter.installCommand(of: version) == "npm install -g @agentclientprotocol/codex-acp@1.2.3")
    }

    @Test("Only a missing npm has a command that puts it right")
    func fix() {
        #expect(ACPAdapterInstaller.InstallError.npmNotFound.fixCommand == "brew install node")
        #expect(ACPAdapterInstaller.InstallError.timedOut.fixCommand == nil)
        #expect(ACPAdapterInstaller.InstallError.failed(exitCode: 1, detail: "").fixCommand == nil)
    }
}
#endif
