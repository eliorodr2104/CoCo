#if os(macOS)
import Testing
@testable import CoCo

@MainActor
struct CLIProxySettingsFormTests {

    @Test("A few models are named and the rest counted")
    func preview() {
        func preview(_ count: Int) -> String {
            CLIProxySettingsForm.preview(of: (0..<count).map { CLIProxyModel(id: "m\($0)") })
        }
        #expect(preview(2) == "m0, m1")
        #expect(preview(6) == "m0, m1, m2, m3, m4, m5")
        #expect(preview(8) == "m0, m1, m2, m3, m4, m5 and 2 more")
    }
}
#endif
