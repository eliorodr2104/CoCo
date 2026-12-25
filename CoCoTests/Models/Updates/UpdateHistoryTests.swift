import Foundation
import Testing
@testable import CoCo

@Suite("Versions that have run here")
struct UpdateHistoryTests {

    private func pending(
        after last  : String?,
        in version  : String,
        isNewInstall: Bool = false,
        hasNews     : Bool = true
    ) -> String? {
        var history = UpdateHistory(lastSeenVersion: last)
        history.noteLaunch(of: version, isNewInstall: isNewInstall) { _ in hasNews }
        #expect(history.lastSeenVersion == version)
        return history.pendingWhatsNewVersion
    }

    @Test("Only a newer version than the last has news, and only if there are any")
    func pending() {
        #expect(pending(after: "0.0.2", in: "0.0.3") == "0.0.3")
        #expect(pending(after: "0.0.9", in: "0.0.10") == "0.0.10")
        #expect(pending(after: "0.0.3", in: "0.0.3") == nil)
        #expect(pending(after: "0.0.4", in: "0.0.3") == nil)
        #expect(pending(after: "0.0.2", in: "0.0.3", hasNews: false) == nil)
    }

    @Test("An app that was used before it kept a history was updated; one never used was not")
    func noHistory() {
        #expect(pending(after: nil, in: "0.0.3") == "0.0.3")
        #expect(pending(after: nil, in: "0.0.3", isNewInstall: true) == nil)
    }

    @Test("A file with less, or more, than this version knows is still read")
    func decoding() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(UpdateHistory.self, from: Data("{}".utf8)) == UpdateHistory())
        let later = try decoder.decode(UpdateHistory.self, from: Data(#"{"lastSeenVersion":"9.0","channel":"beta"}"#.utf8))
        #expect(later == UpdateHistory(lastSeenVersion: "9.0"))
    }
}
