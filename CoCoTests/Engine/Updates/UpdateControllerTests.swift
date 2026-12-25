#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Sparkle")
struct UpdateControllerTests {

    @Test("A bundle without a key never gets an updater, so nothing is asked of the network")
    func missingKey() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CoCo-\(UUID().uuidString).bundle")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "com.reix.coco.tests.updates", "SUPublicEDKey": "", "SUFeedURL": "https://example.invalid"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: folder.appending(path: "Info.plist"))

        let controller = UpdateController(bundle: try #require(Bundle(url: folder)))
        #expect(throws: UpdateError.missingKey) { try controller.start() }
        controller.check()
        controller.proceed()
        controller.cancel()
        #expect(controller.lastCheck == nil)
    }
}
#endif
