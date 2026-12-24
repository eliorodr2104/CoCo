#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ChatToolbarModelTests {

    @Test("The project's folder is looked for when asked, and another project starts from nothing known")
    func folder() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-toolbar-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = ChatToolbarModel(service: GitWorkspaceService())
        #expect(model.folderStatus == nil)

        await model.refresh(folder)
        #expect(model.folderStatus == .missing(folder.standardizedFileURL))

        // Back again, it is seen the next time it is asked for and not before.
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(model.folderStatus?.isAvailable == false)
        await model.refresh(folder)
        #expect(model.folderStatus?.isAvailable == true)

        await model.refresh(nil)
        #expect(model.folderStatus == nil)
    }
}
#endif
