#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("API profile status")
struct APIProfileStatusTests {

    private func models(_ count: Int) -> [CLIProxyModel] {
        (0..<count).map { CLIProxyModel(id: "m\($0)") }
    }

    @Test("A few models are named and the rest counted")
    func preview() {
        #expect(APIProfileStatus.preview(of: models(2)) == "m0, m1")
        #expect(APIProfileStatus.preview(of: models(6)) == "m0, m1, m2, m3, m4, m5")
        #expect(APIProfileStatus.preview(of: models(8)) == "m0, m1, m2, m3, m4, m5 and 2 more")
    }

    @Test("A test has a symbol of its own, and what was not tested claims nothing")
    func badges() {
        #expect(APIProfileStatus.badge(for: .connected(models: [])) == .connected)
        #expect(APIProfileStatus.badge(for: .failed(message: "no")) == .failed)
        #expect(APIProfileStatus.badge(for: .checking) == .checking)
        for state in [CLIProxyConnectionState.unconfigured, .disabled, .notTested] {
            #expect(APIProfileStatus.badge(for: state) == .on)
        }
    }

    @Test("The models of the last test are still told after a relaunch, and as that")
    func remembered() {
        var configuration = CLIProxyConfiguration()
        #expect(APIProfileStatus.words(for: .notTested, configuration: configuration) == "Not tested yet.")
        #expect(APIProfileStatus.models(for: .notTested, configuration: configuration).isEmpty)

        configuration.modelIDs = ["m0"]
        #expect(APIProfileStatus.words(for: .notTested, configuration: configuration) == "1 model at the last test")
        #expect(APIProfileStatus.models(for: .notTested, configuration: configuration) == models(1))
        // What it answers now is newer.
        #expect(APIProfileStatus.models(for: .connected(models: models(3)), configuration: configuration) == models(3))
        #expect(APIProfileStatus.words(for: .connected(models: models(3)), configuration: configuration) == "Connected, 3 models")
    }

    @Test("A failure is told in words, and its code is a click away")
    func failures() {
        func told(_ error: CLIProxyError) -> (words: String, detail: String?) {
            let state = CLIProxyConnectionState.failed(message: error.localizedDescription)
            return (APIProfileStatus.words(for: state, configuration: CLIProxyConfiguration()), APIProfileStatus.detail(for: state))
        }
        let refused = told(.unauthorized(status: 401, sentKey: true))
        #expect(refused.words == "The server refused the API key.")
        #expect(refused.detail == "The server refused the API key (HTTP 401).")
        #expect(told(.unreachable(.cannotConnectToHost)).words == "The server cannot be reached. Check that it is running.")
        #expect(told(.timedOut).detail == nil)
        #expect(APIProfileStatus.detail(for: .notTested) == nil)
    }
}
#endif
