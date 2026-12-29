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

    @Test("The pointer lights only what is not chosen", arguments: [
        ("HTTP", "HTTP", "Stdio", true), ("HTTP", "HTTP", "HTTP", false), ("HTTP", "SSE", "Stdio", false), ("HTTP", nil, "Stdio", false),
    ])
    func lit(value: String, hovered: String?, selection: String, expected: Bool) {
        #expect(SettingsSegmented.isLit(value, hovered: hovered, selection: selection) == expected)
    }
}
