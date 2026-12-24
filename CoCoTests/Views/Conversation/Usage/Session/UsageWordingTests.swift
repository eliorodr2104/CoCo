import Foundation
import Testing
@testable import CoCo

struct UsageWordingTests {

    @Test("Token counts are short", arguments: [
        (0, "0"), (999, "999"), (48_200, "48.2k"), (200_000, "200k"), (999_999, "1M"), (1_250_000, "1.2M"),
    ])
    func tokens(count: Int, expected: String) {
        // The decimal sign is the reader's.
        #expect(UsageWording.tokens(count).replacing(",", with: ".") == expected)
    }

    @Test("A share is said only against a size the agent named")
    func context() {
        #expect(UsageWording.context(.waiting, of: .codex) == "Appears after the first answer")
        #expect(UsageWording.context(.unreported, of: .mistral) == "Mistral doesn’t report context")
        #expect(UsageWording.context(.tokens(500), of: .codex) == "500 tokens")
        #expect(UsageWording.context(.share(used: 50_000, of: 200_000), of: .codex).hasPrefix("50k of 200k · 25"))
    }
}
