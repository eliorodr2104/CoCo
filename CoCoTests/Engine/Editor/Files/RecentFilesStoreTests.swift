import Foundation
import Testing
@testable import CoCo

@Suite("Recent files")
struct RecentFilesStoreTests {

    private func file(_ name: String, in project: ProjectFolder) throws -> ProjectFile {
        let root = try #require(RealPath.of(project.root.path(percentEncoded: false)))
        return ProjectFile(root: root, path: "\(root)/\(name)")
    }

    @Test("The newest come first, each once and no more than eight, and are there at the next launch")
    func keepsTheNewest() async throws {
        let project = try ProjectFolder(Dictionary(uniqueKeysWithValues: (1...10).map { ("In/\($0).txt", "") }))
        let url     = project.outside.appending(path: "recent.json")
        let store   = RecentFilesStore(fileURL: url)
        for number in 1...10 { await store.note(try file("In/\(number).txt", in: project)) }
        await store.note(try file("In/5.txt", in: project))

        let names = ["5", "10", "9", "8", "7", "6", "4", "3"].map { "In/\($0).txt" }
        #expect(await store.files(in: project.root).map(\.relativePath) == names)
        #expect(await RecentFilesStore(fileURL: url).files(in: project.root).map(\.relativePath) == names)
        #expect(await store.files(in: project.outside).isEmpty)
    }

    @Test("One that is deleted is forgotten, and none while the whole project is away")
    func forgetsTheDeleted() async throws {
        let project = try ProjectFolder(["a.txt": "", "b.txt": ""])
        let store   = RecentFilesStore(fileURL: nil)
        for name in ["a.txt", "b.txt"] { await store.note(try file(name, in: project)) }

        let away = project.base.appending(path: "Away")
        try FileManager.default.moveItem(at: project.root, to: away)
        #expect(await store.files(in: project.root).isEmpty)
        try FileManager.default.moveItem(at: away, to: project.root)
        #expect(await store.files(in: project.root).map(\.name) == ["b.txt", "a.txt"])

        try project.remove("b.txt")
        #expect(await store.files(in: project.root).map(\.name) == ["a.txt"])
        try project.write("", to: "b.txt")
        #expect(await store.files(in: project.root).map(\.name) == ["a.txt"])
    }
}
