#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("File tree actions", .timeLimit(.minutes(1)))
struct FileTreeActionsTests {

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    @Test("New files and folders are made, and never over what is there")
    func creating() throws {
        let project = try ProjectFolder(["a.txt": "kept"])
        let file    = try FileTreeActions.newFile(named: " b.txt ", in: project.root)
        let folder  = try FileTreeActions.newFolder(named: "Sub", in: project.root)
        #expect(file.lastPathComponent == "b.txt" && exists(file) && exists(folder))
        #expect(throws: FileTreeActionError.exists("a.txt")) { try FileTreeActions.newFile(named: "a.txt", in: project.root) }
        #expect(throws: FileTreeActionError.exists("Sub")) { try FileTreeActions.newFolder(named: "Sub", in: project.root) }
        #expect(try String(contentsOf: project.url("a.txt"), encoding: .utf8) == "kept")
    }

    @Test("A rename takes a good name that is free")
    func renaming() throws {
        let project = try ProjectFolder(["a.txt": "a", "b.txt": "b"])
        for name in ["", "  ", "..", "x/y"] {
            #expect(throws: FileTreeActionError.badName) { try FileTreeActions.rename(project.url("a.txt"), to: name) }
        }
        #expect(throws: FileTreeActionError.exists("b.txt")) { try FileTreeActions.rename(project.url("a.txt"), to: "b.txt") }
        #expect(try String(contentsOf: project.url("b.txt"), encoding: .utf8) == "b")
        let upper = try FileTreeActions.rename(project.url("a.txt"), to: "A.txt")
        let moved = try FileTreeActions.rename(upper, to: "c.txt")
        #expect(exists(moved) && !exists(project.url("a.txt")))
    }

    @Test("A copy is beside the original, under a name of its own")
    func duplicating() async throws {
        let project = try ProjectFolder(["a.txt": "a", ".env": "", "Dir.v2/in": ""])
        #expect(try await FileTreeActions.duplicate(project.url("a.txt"), isFolder: false).lastPathComponent == "a copy.txt")
        #expect(try await FileTreeActions.duplicate(project.url("a.txt"), isFolder: false).lastPathComponent == "a copy 2.txt")
        #expect(try await FileTreeActions.duplicate(project.url(".env"), isFolder: false).lastPathComponent == ".env copy")
        #expect(try await FileTreeActions.duplicate(project.url("Dir.v2"), isFolder: true).lastPathComponent == "Dir.v2 copy")
    }

    @Test("A path is told from the project's folder")
    func relative() {
        #expect(FileTreeActions.relativePath(of: "/p/App/a.swift", in: "/p") == "App/a.swift")
        #expect(FileTreeActions.relativePath(of: "/pa/a.swift", in: "/p") == "/pa/a.swift")
    }

    @Test("What goes to the Trash is gone, and only an empty file is not asked about")
    func trashing() async throws {
        let project = try ProjectFolder(["coco-trash-test-full.txt": "a", "coco-trash-test-empty.txt": ""])
        #expect(FileTreeActions.needsConfirmation(project.url("coco-trash-test-full.txt"), isFolder: false))
        #expect(!FileTreeActions.needsConfirmation(project.url("coco-trash-test-empty.txt"), isFolder: false))
        #expect(FileTreeActions.needsConfirmation(project.root, isFolder: true))
        let url     = project.url("coco-trash-test-empty.txt")
        let resting = try await FileTreeActions.trash(url)
        #expect(!exists(url))
        // Not left in the person's Trash.
        if let resting { try FileManager.default.removeItem(at: resting) }
        await #expect(throws: FileTreeActionError.self) { try await FileTreeActions.trash(url) }
    }

    @Test("The workspace or project of a folder is found, the workspace first")
    func xcode() async throws {
        let none   = try ProjectFolder(["a.txt": ""])
        let both   = try ProjectFolder(["App.xcodeproj/project.pbxproj": "", "App.xcworkspace/contents": ""])
        let nested = try ProjectFolder(["ios/App.xcodeproj/project.pbxproj": ""])
        #expect(await FileTreeActions.xcodeProject(in: none.root) == nil)
        #expect(await FileTreeActions.xcodeProject(in: both.root)?.lastPathComponent == "App.xcworkspace")
        #expect(await FileTreeActions.xcodeProject(in: nested.root)?.lastPathComponent == "App.xcodeproj")
    }
}
#endif
