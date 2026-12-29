#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("What is said before the app goes without some files saved")
struct UnsavedFilesWarningTests {

    @Test("With everything saved nothing is asked, and otherwise the answer counts", arguments: [UnsavedFilesWarning.quit, .restart])
    func asks(warning: UnsavedFilesWarning) {
        var asked = 0
        for answer in [true, false] {
            let accepts: @MainActor (NSAlert) -> Bool = { _ in
                asked += 1
                return answer
            }
            #expect(warning.isAccepted([], ask: accepts))
            #expect(warning.isAccepted(["a.txt"], ask: accepts) == answer)
        }
        #expect(asked == 2)
    }

    @Test("It names the files. Going on is never what Return does, and Esc never goes on")
    func words() {
        let one  = UnsavedFilesWarning.quit.alert(for: ["App.swift"])
        let some = UnsavedFilesWarning.quit.alert(for: ["App.swift", "README.md"])
        #expect(one.messageText == "“App.swift” is not saved")
        #expect(some.messageText == "2 files are not saved")
        #expect(some.informativeText.contains("App.swift") && some.informativeText.contains("README.md"))
        #expect(some.buttons.map(\.title) == ["Cancel", "Quit Anyway"])
        #expect(some.buttons.last?.hasDestructiveAction == true && some.buttons.last?.keyEquivalent == "")
        #expect(UnsavedFilesWarning.restart.alert(for: ["App.swift"]).buttons.map(\.title) == ["OK"])
    }
}
#endif
