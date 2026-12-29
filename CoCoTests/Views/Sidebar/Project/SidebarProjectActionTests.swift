#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Menu of a project")
struct SidebarProjectActionTests {

    private let folder = URL(filePath: "/tmp/My Project", directoryHint: .isDirectory)

    @Test("Each has an icon the system knows and a name of its own, and only removing is destructive")
    func words() {
        let all = SidebarProjectAction.allCases
        #expect(Set(all.map(\.title)).count == all.count && Set(all.map(\.symbol)).count == all.count)
        for action in all {
            #expect(NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil) != nil, "\(action)")
            #expect(action.role == (action == .remove ? .destructive : nil))
        }
    }

    @Test("It offers what can be undone where it was done")
    func offers() {
        var project = SidebarProject(name: "P", folderURL: folder)
        #expect(SidebarProjectAction.menu(for: project) == [[.newChat], [.rename, .pin, .archive], [.reveal, .copyPath], [.remove]])
        project.isPinned = true
        #expect(SidebarProjectAction.menu(for: project)[1] == [.rename, .unpin, .archive])
        project.isPinned   = false
        project.isArchived = true
        #expect(SidebarProjectAction.menu(for: project)[1] == [.rename, .unarchive])
        // Where nobody can do them, they are not there, and neither is their line.
        #expect(SidebarProjectAction.menu(for: project, canStartChat: false, canReveal: false, canRemove: false) == [[.rename, .unarchive], [.copyPath]])
    }

    @Test("A project at work is not put away, and one without a folder has no path")
    func enabled() {
        let busy = SidebarProject(name: "P", threads: [SidebarThread(title: "", lastMessageAt: .now, status: .waiting)])
        let off  = SidebarProjectAction.allCases.filter { !$0.isEnabled(for: busy) }
        #expect(off == [.archive, .reveal, .copyPath])
        #expect(SidebarProjectAction.allCases.allSatisfy { $0.isEnabled(for: SidebarProject(name: "P", folderURL: folder)) })
    }

    @Test("The path is copied as it is on disk, and without one what was copied stays")
    func copiesPath() {
        // Not the one of the person who runs this.
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let linked  = SidebarProject(name: "P", folderURL: folder)
        let bare    = SidebarProject(name: "Q")
        let sidebar = SidebarViewModel(projects: [linked, bare])

        sidebar.copyPath(ofProject: linked.id, to: pasteboard)
        #expect(pasteboard.string(forType: .string) == "/tmp/My Project")
        sidebar.copyPath(ofProject: bare.id, to: pasteboard)
        #expect(pasteboard.string(forType: .string) == "/tmp/My Project")
    }
}
#endif
