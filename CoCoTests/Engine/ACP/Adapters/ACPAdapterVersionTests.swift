import Testing
@testable import CoCo

@Suite("ACP adapter version")
struct ACPAdapterVersionTests {

    @Test("A whole version is read, with or without a v, and what it was built with is left out", arguments: [
        ("1.2.3", "1.2.3"),
        ("v0.120.1", "0.120.1"),
        ("1.0.0-beta.2", "1.0.0-beta.2"),
        ("1.0.0-x-y.7", "1.0.0-x-y.7"),
        ("2.0.0+build.5", "2.0.0"),
        ("2.0.0-rc.1+sha.0a1", "2.0.0-rc.1"),
    ])
    func reads(text: String, expected: String) {
        #expect(ACPAdapterVersion(text)?.description == expected)
    }

    @Test("Anything else is no version, so it never gets into a command", arguments: [
        "", "latest", "1", "1.2", "1.2.3.4", "01.2.3", "1.2.03", "1.2.x", " 1.2.3", "1.2.3 ", "1.2.3\n", "vv1.2.3", "-1.2.3",
        "1.2.3-", "1.2.3-a..b", "1.2.3-01", "1.2.3+", "1.2.3; rm -rf /", "1.2.3 --registry=x", "١.٢.٣",
        "99999999999999999999.0.0",
    ])
    func refuses(text: String) {
        #expect(ACPAdapterVersion(text) == nil)
    }

    @Test("Each is older than the next: numbers count as numbers, and a release comes after all that led to it")
    func order() throws {
        let versions = try [
            "0.9.9", "0.10.0", "0.120.1", "1.0.0-1", "1.0.0-2", "1.0.0-10", "1.0.0-99999999999999999999999", "1.0.0-alpha", "1.0.0-alpha.1",
            "1.0.0-alpha.beta", "1.0.0-beta.2", "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "1.0.1", "1.1.0", "2.0.0",
        ].map { try #require(ACPAdapterVersion($0)) }

        for (index, version) in versions.enumerated() {
            #expect(versions[..<index].allSatisfy { $0 < version }, "\(version)")
            #expect(versions[index...].allSatisfy { !($0 < version) }, "\(version)")
        }
    }

    @Test("Two that differ only in how they are written are the same")
    func equal() {
        #expect(ACPAdapterVersion("v1.2.3") == ACPAdapterVersion("1.2.3+7"))
        #expect(ACPAdapterVersion("1.2.3") != ACPAdapterVersion("1.2.3-rc.1"))
    }
}
