import Testing
@testable import CoCo

@MainActor
@Suite("Settings segmented")
struct SettingsSegmentedTests {

    @Test("The arrows go to the one beside, and stop at the ends", arguments: [
        ("HTTP", -1, "Stdio"), ("HTTP", 1, "SSE"), ("Stdio", -1, "Stdio"), ("SSE", 1, "SSE"), ("FTP", 1, "FTP"),
    ])
    func neighbour(from: String, step: Int, expected: String) {
        #expect(SettingsSegmented.neighbour(of: from, in: ["Stdio", "HTTP", "SSE"], by: step) == expected)
    }
}
