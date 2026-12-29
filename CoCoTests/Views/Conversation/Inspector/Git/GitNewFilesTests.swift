#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("New files Git does not know yet, as the changes show them")
struct GitNewFilesTests {

    /// The changes of a new repository with nothing in it but `files`.
    private func changes(of files: [String: Data]) async throws -> GitChangesViewModel {
        let root = FileManager.default.temporaryDirectory.appending(path: "coco-new-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let git = Process()
        git.executableURL       = GitWorkspaceService.defaultExecutableURL
        git.arguments           = ["init", "--quiet"]
        git.currentDirectoryURL = root
        try git.run()
        git.waitUntilExit()
        for (name, data) in files { try data.write(to: root.appending(path: name)) }

        let model = GitChangesViewModel(service: GitWorkspaceService())
        model.load(directoryURL: root)
        for _ in 0 ..< 1_000 where model.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        try #require(!model.isLoading && model.files.count == files.count)
        return model
    }

    private func note(of name: String, in model: GitChangesViewModel) throws -> String? {
        model.select(try #require(model.files.first { $0.path == name }))
        return model.note
    }

    @Test("One too large, binary or empty has no lines and says why, and a long one says how many are left out")
    func eachFile() async throws {
        let lines = Data((1 ... 5_000).map { "\($0)\n" }.joined().utf8)
        let model = try await changes(of: [
            "binary.dat": Data([0x89, 0x50, 0x00]) + Data(repeating: 0x41, count: 2 * 1024 * 1024),
            "empty.txt" : Data(),
            "huge.txt"  : Data(repeating: 0x0A, count: 512 * 1024 + 1),
            "long.txt"  : lines,
            "short.txt" : Data("one\ntwo".utf8),
        ])
        #expect(try note(of: "binary.dat", in: model) == "Not a text file, so there are no lines to show.")
        #expect(try note(of: "empty.txt", in: model) == "A new file with nothing in it.")
        #expect(try note(of: "huge.txt", in: model)?.hasSuffix("too large to show here.") == true)
        #expect(try note(of: "short.txt", in: model) == nil)
        #expect(try note(of: "long.txt", in: model) == nil)
        #expect(model.longestPatch == DiffDocument.maximumLines)
        for _ in 0 ..< 200 where model.document?.path != "long.txt" { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.document?.leftOver == 5_000 - DiffDocument.maximumLines)
    }

    @Test("Together they have no more lines than there is room for, and the others say so")
    func allOfThem() async throws {
        let lines = Data(repeating: 0x0A, count: 400_000)
        let model = try await changes(of: Dictionary(uniqueKeysWithValues: (0 ..< 40).map { ("\($0).txt", lines) }))
        let notes = try model.files.map { try note(of: $0.path, in: model) }
        #expect(notes.count { $0 == nil } == 100_000 / DiffDocument.maximumLines)
        #expect(Set(notes.compactMap(\.self)) == ["There are too many new files to show this one here."])
    }
}
#endif
