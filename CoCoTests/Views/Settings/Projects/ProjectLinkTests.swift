#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Link status of a project in Settings")
struct ProjectLinkTests {

    private nonisolated static let folder = URL(filePath: "/tmp/My Work", directoryHint: .notDirectory)
    private nonisolated static let remote = "github.com/coco/work"

    @Test("A folder is linked with its remote, a file is not a folder, and what is gone is missing")
    func reads() throws {
        let files  = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "ProjectLinkTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder.appending(path: ".git"), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }

        #expect(ProjectLink.read(folder) == .linked(folder, remote: nil))

        let config = folder.appending(path: ".git/config")
        try Data("[remote \"origin\"]\n\turl = https://github.com/coco/work.git\n".utf8).write(to: config)
        let remote = try #require(LocalSessionImportService.readSanitizedGitRemote(for: folder))
        #expect(ProjectLink.read(folder) == .linked(folder, remote: remote))
        #expect(ProjectLink.read(config) == .notFolder(config))

        let gone = folder.appending(path: "gone")
        #expect(ProjectLink.read(gone) == .missing(gone))
    }

    @Test("Only a folder that is there is green; one that is not warns, and none at all is quiet")
    func signs() {
        #expect(ProjectLink.linked(Self.folder, remote: nil).color == .green)
        #expect(ProjectLink.missing(Self.folder).color == .orange)
        #expect(ProjectLink.notFolder(Self.folder).color == .orange)
        #expect(ProjectLink.unlinked.color == nil)
        #expect(ProjectLink.checking(Self.folder).color == nil)
    }

    @Test("Every state has a symbol the system draws, and linked is told from the others without its colour", arguments: [
        ProjectLink.checking(folder), .linked(folder, remote: nil), .missing(folder), .notFolder(folder), .unlinked,
    ])
    func symbols(link: ProjectLink) {
        #expect(NSImage(systemSymbolName: link.symbol, accessibilityDescription: nil) != nil)
        if link != .linked(Self.folder, remote: nil) {
            #expect(link.symbol != ProjectLink.linked(Self.folder, remote: nil).symbol)
        }
    }

    @Test("VoiceOver hears the name, how it is linked, the whole path, the remote and the overrides", arguments: [
        (ProjectLink.linked(folder, remote: remote), true, "Work, Linked, /tmp/My Work, github.com/coco/work, Overrides"),
        (.linked(folder, remote: nil), false, "Work, Linked, /tmp/My Work"),
        (.missing(folder), false, "Work, Folder not found, /tmp/My Work"),
        (.notFolder(folder), false, "Work, Not a folder, /tmp/My Work"),
        (.unlinked, false, "Work, No folder linked"),
    ])
    func speaks(link: ProjectLink, hasOverrides: Bool, words: String) {
        #expect(ProjectSettingsRow.spokenLabel(name: "Work", link: link, hasOverrides: hasOverrides) == words)
    }
}
#endif
