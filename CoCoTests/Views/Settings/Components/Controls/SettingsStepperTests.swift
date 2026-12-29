import Testing
@testable import CoCo

@MainActor
@Suite("Settings stepper")
struct SettingsStepperTests {

    @Test("What was typed is the nearest there can be, or what there was", arguments: [
        ("16", 16), (" 16 ", 16), ("4", 10), ("900", 24), ("-3", 10), ("", 13), ("big", 13), ("12.5", 13),
    ])
    func settled(text: String, expected: Int) {
        #expect(SettingsStepper.settled(text, from: 13, in: 10...24) == expected)
    }
}
