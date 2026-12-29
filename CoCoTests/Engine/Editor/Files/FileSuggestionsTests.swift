import Foundation
import Testing
@testable import CoCo

@Suite("File suggestions")
struct FileSuggestionsTests {

    @Test("The nearest of each kind of beginning comes first, then what is nearest to the top, and nothing there is no text of")
    func findsWhereToBegin() async throws {
        let project = try ProjectFolder([
            "README.md"                             : "",
            "Package.swift"                         : "",
            "LICENSE"                               : "",
            ".env"                                  : "",
            "logo.png"                              : "",
            "node_modules/index.js"                 : "",
            "Demo.xcodeproj/project.pbxproj"        : "",
            "Sources/README.md"                     : "",
            "Sources/Demo/DemoApp.swift"            : "",
            "Sources/Demo/main.ts"                  : "",
            "Sources/Demo/Far/index.js"             : "",
        ])
        try project.link("AGAIN", to: project.url("LICENSE"))
        try project.link("out.txt", to: project.outside)

        let found = await FileTreeReader.suggestions(in: project.root, limit: 20).map(\.relativePath)
        #expect(found == [
            "README.md", "Package.swift", "Sources/Demo/DemoApp.swift", "Sources/Demo/main.ts", "Demo.xcodeproj",
            "LICENSE", "Sources/README.md",
        ])
        #expect(await FileTreeReader.suggestions(in: project.root, limit: 2).count == 2)
        #expect(await FileTreeReader.suggestions(in: project.url("gone"), limit: 2).isEmpty)
    }

    @MainActor
    @Test("They fill up what the recent files leave, are none of those, and go once there are enough")
    func goWithTheRecent() async throws {
        let project = try ProjectFolder(Dictionary(uniqueKeysWithValues: (1...9).map { ("\($0).txt", "") }))
        let root    = try #require(RealPath.of(project.root.path(percentEncoded: false)))
        let store   = RecentFilesStore(fileURL: nil)
        let session = EditorSession(folder: project.root, files: EditorFileStore(), recentFiles: store)
        await session.loadOffers()
        #expect(session.recents.isEmpty && session.suggestions.count == 8)

        for number in 1...5 { await store.note(ProjectFile(root: root, path: "\(root)/\(number).txt")) }
        await session.loadOffers()
        #expect(session.recents.count == 5 && session.suggestions.map(\.name) == ["6.txt", "7.txt", "8.txt"])

        await store.note(ProjectFile(root: root, path: "\(root)/6.txt"))
        await session.loadOffers()
        #expect(session.recents.count == 6 && session.suggestions.isEmpty)
    }
}
