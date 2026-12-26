import Foundation
import Testing
@testable import CoCo

@Suite("Why there are no limits")
struct PoolIssueTests {

    private static let origin = "https://example.com:443"

    private func issue(
        address  : String = "https://example.com",
        isEnabled: Bool = true,
        keyOrigin: String? = origin,
        _ state  : CLIProxyLimitsLoadState = .idle
    ) -> PoolIssue? {
        var configuration = CLIProxyConfiguration()
        configuration.baseURLString       = address
        configuration.isEnabled           = isEnabled
        configuration.managementKeyOrigin = keyOrigin
        return PoolIssue(configuration: configuration, state: state)
    }

    private func failed(_ cause: CLIProxyError) -> CLIProxyLimitsLoadState {
        .failed(message: cause.localizedDescription, isAuthError: true, previous: nil, cause: cause)
    }

    @Test("What is still to be set up is told in the order it is done, and is no failure")
    func setup() {
        #expect(issue(address: "")?.title == "Save the server address first")
        #expect(issue(isEnabled: false)?.title == "Turn on “Use in chats” to see account limits")
        #expect(issue(keyOrigin: nil)?.title == "Add a management key to see limits")
        #expect(issue(keyOrigin: nil)?.weight == .note)
        #expect(issue(keyOrigin: "https://other.example.com:443")?.title == "Management key saved for another server")
        #expect(issue() == nil)
        #expect(issue(.loading(previous: nil)) == nil)
    }

    @Test("Each failure has a headline and a way out", arguments: [
        (CLIProxyError.unauthorized(status: 401, sentKey: true), "Management key rejected", "Replace it to avoid a 30-minute lockout."),
        (.unauthorized(status: 403, sentKey: true), "The server refused this Mac", "Allow remote management there. After several wrong keys, wait 30 minutes."),
        (.managementUnavailable(status: 404), "Management is off on this server", "Set a management key in the server’s config, then refresh."),
        (.unreachable(.cannotConnectToHost), "Server unreachable", "Check that CLIProxyAPI is running, then refresh."),
        (.timedOut, "The server took too long to answer", "Refresh in a moment."),
        (.rateLimited(retryAfter: 30), "Too many requests", "Wait a minute, then refresh."),
        (.http(status: 429), "Too many requests", "Wait a minute, then refresh."),
        (.http(status: 500), "The server had a problem", "Refresh in a moment, or check its log."),
    ])
    func failures(cause: CLIProxyError, title: String, fix: String) throws {
        let issue = try #require(issue(failed(cause)))
        #expect(issue.title == title && issue.fix == fix)
        // The code is there for whoever asks.
        #expect(issue.detail == cause.localizedDescription)
    }

    @Test("No code, JSON or em dash in what is shown at once", arguments: [
        CLIProxyError.unauthorized(status: 401, sentKey: true), .unauthorized(status: 403, sentKey: false), .http(status: 502), .redirected,
        .tooLarge, .notAModelList, .timedOut, .unreachable(.notConnectedToInternet), .rateLimited(retryAfter: nil),
        .quotaExhausted(resetsAt: nil), .serviceUnavailable(status: 503, retryAfter: 9), .invalidResponse, .cancelled,
        .noUsableAccount(summary: #"{"error":"none"}"#), .managementUnavailable(status: 405),
    ])
    func plainWords(cause: CLIProxyError) throws {
        let issue = PoolIssue(cause)
        for words in [issue.title, try #require(issue.fix)] {
            #expect(!words.contains("—") && !words.contains("{") && !words.contains("HTTP") && !words.contains("rror "))
            #expect(words.firstMatch(of: /\b[45]\d\d\b/) == nil)
        }
    }

    @Test("A key the Keychain does not give is not blamed on the server")
    func keychain() {
        let issue = issue(.failed(message: "no", isAuthError: true, previous: nil))
        #expect(issue?.title == "The management key could not be read" && issue?.fix == "Enter it again.")
    }
}
