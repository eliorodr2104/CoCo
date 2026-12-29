#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("Provider failure")
struct ProviderFailureTests {

    private nonisolated static let denied = """
    npm error code EACCES
    npm error syscall mkdir
    npm error path /usr/local/lib/node_modules/@agentclientprotocol
    npm error errno -13
    npm error Error: EACCES: permission denied, mkdir '/usr/local/lib/node_modules/@agentclientprotocol'
    npm error A complete log of this run can be found in: /Users/somebody/.npm/_logs/debug-0.log
    """

    private nonisolated static let crash = """
    node:internal/modules/run_main:123
        triggerUncaughtException(
        ^

    TypeError [ERR_INVALID_ARG]: The "path" argument must be a string
        at Object.<anonymous> (/opt/homebrew/lib/node_modules/adapter/dist/index.js:37:14)
        at Module._compile (node:internal/modules/cjs/loader:1554:14)

    Node.js v24.1.0
    """

    @Test("What npm and node tell by a code is told in words", arguments: [
        (denied, "npm can’t write to its global folder"),
        ("npm ERR! code EPERM", "npm can’t write to its global folder"),
        ("npm warn deprecated x\nnpm error code ENOTFOUND\nnpm error network request failed", "npm’s registry can’t be reached"),
        ("npm error code ETARGET\nnpm error notarget No matching version found", "npm doesn’t have this version of the adapter"),
        ("npm error code EBADENGINE", "The adapter needs another version of Node.js"),
        ("npm error code SELF_SIGNED_CERT_IN_CHAIN", "npm doesn’t trust the registry’s certificate"),
        ("env: node: No such file or directory", "Node.js was not found on this Mac"),
        ("Error: Cannot find module '/opt/x.js'\nRequire stack:\n- /opt/y.js", "Its installation is incomplete. Install it again"),
        ("request to https://example.com failed, reason: connect ECONNREFUSED 127.0.0.1:443", "The server can’t be reached"),
    ])
    func codes(message: String, line: String) {
        let failure = ProviderFailure(message)
        #expect(failure.line == line)
        #expect(failure.output == message)
    }

    @Test("Out of all the rest the reason is read, without what is around it", arguments: [
        (crash, "The \"path\" argument must be a string"),
        ("npm error code ELIFECYCLE\nnpm error errno 1\nnpm error The postinstall script failed.", "The postinstall script failed"),
        (#"API Error: 529 {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#, "Overloaded"),
        (#"{"error":"Model not found."}"#, "Model not found"),
        ("\u{1B}[31merror:\u{1B}[0m unknown option '--acp'", "Unknown option '--acp'"),
        ("fatal: it broke\nand more of it", "It broke"),
        (
            "Your plan does not include this model, so nothing was started for it on this Mac. Choose another one and then try again.",
            "Your plan does not include this model, so nothing was started for it on this Mac"
        ),
    ])
    func reasons(message: String, line: String) {
        #expect(ProviderFailure(message).line == line)
        #expect(ProviderFailure(message).output != nil)
    }

    @Test("npm's code is found above the stack trace and the advice it prints after it")
    func longInstall() {
        let trace   = (0 ..< 12).map { "npm error     at async Arborist.step\($0) (/opt/homebrew/lib/node_modules/npm/lib/arborist/reify.js:\($0):20)" }
        let advice  = "npm error If you believe this might be a permissions issue, please double-check the permissions of the file."
        let said    = ([Self.denied] + trace + [String](repeating: advice, count: 4)).joined(separator: "\n")
        let failure = ProviderFailure(ACPAdapterInstaller.InstallError.failed(exitCode: 243, detail: said).localizedDescription)
        #expect(failure.line == "npm can’t write to its global folder")
        #expect(failure.output == said)
    }

    @Test("Of a very long output the end is kept, from the start of a line on")
    func veryLong() throws {
        let lines  = (0 ..< 400).map { "line \($0) of all the agent said" }
        let output = try #require(ProviderFailure(lines.joined(separator: "\n")).output)
        let kept   = output.components(separatedBy: "\n")
        #expect(output.count > 3900 && output.count < 4000)
        #expect(kept == Array(lines.suffix(kept.count)))
        // One line that is longer than all that is read is not dropped.
        #expect(ProviderFailure(String(repeating: "x", count: 5000)).line.count == 4000)
    }

    @Test("A short message is told as it is, and there is nothing more to show")
    func short() {
        #expect(ProviderFailure("It broke.").line == "It broke")
        #expect(ProviderFailure("It broke.").output == nil)
        #expect(ProviderFailure("It broke. Try again.").line == "It broke. Try again.")
        #expect(ProviderFailure(" \n").line == "It did not answer")
        #expect(ProviderFailure(" \n").output == nil)
        // Nothing but noise says nothing, and can still be looked at.
        #expect(ProviderFailure("    at x (y.js:1:2)").line == "It did not answer")
        #expect(ProviderFailure("    at x (y.js:1:2)").output != nil)
    }

    @Test("CoCo's own errors are one short line without the protocol they came through", arguments: [
        (ProviderError.processNotRunning, "It stopped before it answered"),
        (.timeout(method: "session/new"), "It did not answer in time"),
        (.executableNotFound("codex-acp"), "codex-acp was not found on this Mac"),
        (.transportFailed(crash), "The \"path\" argument must be a string"),
        (.rpcError(code: -32603, message: "Internal error"), "Internal error"),
    ])
    func own(error: ProviderError, line: String) {
        guard case .failed(let message) = ProviderTest(error: error) else {
            Issue.record("Not a failure")
            return
        }
        #expect(ProviderFailure(message).line == line)
    }

    @Test("Every way an install can fail fits on one line")
    func installs() {
        let errors: [ACPAdapterInstaller.InstallError] = [
            .npmNotFound, .timedOut, .binaryMissingAfterInstall(executable: "claude-agent-acp"), .failed(exitCode: 1, detail: ""),
            .failed(exitCode: 243, detail: Self.denied),
        ]
        let lines = errors.map { ProviderFailure($0.localizedDescription).line }
        #expect(lines.filter { $0.count > 60 || $0.contains("\u{2014}") || $0.contains("\n") }.isEmpty)
        #expect(lines.last == "npm can’t write to its global folder")
    }
}
#endif
