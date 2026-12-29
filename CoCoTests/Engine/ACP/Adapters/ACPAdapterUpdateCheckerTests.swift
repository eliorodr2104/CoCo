#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// npm is never asked: each checker is given its own way of reading.
@Suite("ACP adapter update checker")
struct ACPAdapterUpdateCheckerTests {

    private nonisolated static let package = "@agentclientprotocol/codex-acp"

    private nonisolated final class Registry: Sendable {
        private let asked = Mutex<[URL]>([])
        var requests: [URL] { asked.withLock { $0 } }
        func note(_ url: URL) -> Int { asked.withLock { $0.append(url); return $0.count } }
    }

    private nonisolated static func answer(_ version: String, name: String = package) -> Data {
        Data(#"{"name":"\#(name)","version":"\#(version)","dist":{}}"#.utf8)
    }

    @Test("The slash of a scoped name is part of the name")
    func scoped() {
        #expect(
            ACPAdapterUpdateChecker.url(for: "@agentclientprotocol/claude-agent-acp")?.absoluteString
                == "https://registry.npmjs.org/@agentclientprotocol%2Fclaude-agent-acp/latest"
        )
        #expect(ACPAdapterUpdateChecker.url(for: "npm")?.absoluteString == "https://registry.npmjs.org/npm/latest")
        for adapter in ACPAdapterRecommendation.all.values {
            #expect(ACPAdapterUpdateChecker.url(for: adapter.packageName)?.host() == "registry.npmjs.org")
        }
    }

    @Test("A name npm would not take leads nowhere", arguments: [
        "", "@", "@scope", "@scope/", "/name", "a/b", "@a/b/c", "../x", "@a/../b", "Name", "a b", "a?b", "a#b", "a%2Fb",
    ])
    func names(name: String) async {
        #expect(ACPAdapterUpdateChecker.url(for: name) == nil)

        let registry = Registry()
        let checker  = ACPAdapterUpdateChecker { _ = registry.note($0); return Self.answer("1.0.0", name: name) }
        #expect(await checker.latestVersion(of: name) == nil)
        #expect(registry.requests.isEmpty)
    }

    @Test("npm is asked once, and again only when its answer is old")
    func cache() async {
        let registry = Registry()
        let fetch: ACPAdapterUpdateChecker.Fetch = { Self.answer("1.0.\(registry.note($0))") }

        let lasting = ACPAdapterUpdateChecker(lifetime: .seconds(3600), fetch: fetch)
        #expect(await lasting.latestVersion(of: Self.package) == ACPAdapterVersion("1.0.1"))
        #expect(await lasting.latestVersion(of: Self.package) == ACPAdapterVersion("1.0.1"))
        #expect(registry.requests.count == 1)

        let brief = ACPAdapterUpdateChecker(lifetime: .zero, fetch: fetch)
        #expect(await brief.latestVersion(of: Self.package) == ACPAdapterVersion("1.0.2"))
        #expect(await brief.latestVersion(of: Self.package) == ACPAdapterVersion("1.0.3"))
    }

    @Test("Those who ask at the same time share one question")
    func shared() async {
        let registry = Registry()
        let checker  = ACPAdapterUpdateChecker {
            _ = registry.note($0)
            try await Task.sleep(for: .milliseconds(50))
            return Self.answer("1.0.0")
        }
        await withTaskGroup { group in
            for _ in 0 ..< 5 { group.addTask { #expect(await checker.latestVersion(of: Self.package) != nil) } }
        }
        #expect(registry.requests.count == 1)
    }

    @Test("Whatever is no clear answer about that very package means that nothing is known", arguments: [
        "", "not json", "{}", #"{"name":"@agentclientprotocol/codex-acp"}"#, #"{"version":"9.0.0"}"#,
        #"{"name":"another","version":"9.0.0"}"#, #"{"name":"@agentclientprotocol/codex-acp","version":"latest"}"#,
        #"{"name":"@agentclientprotocol/codex-acp","version":9}"#, #"{"error":"not found"}"#,
    ])
    func malformed(body: String) async {
        let checker = ACPAdapterUpdateChecker { _ in Data(body.utf8) }
        #expect(await checker.latestVersion(of: Self.package) == nil)
    }

    @Test("Offline nothing is known, and it is asked again the next time")
    func offline() async {
        let registry = Registry()
        let checker  = ACPAdapterUpdateChecker {
            guard registry.note($0) > 1 else { throw URLError(.notConnectedToInternet) }

            return Self.answer("2.0.0")
        }
        #expect(await checker.latestVersion(of: Self.package) == nil)
        #expect(await checker.latestVersion(of: Self.package) == ACPAdapterVersion("2.0.0"))
    }
}
#endif
