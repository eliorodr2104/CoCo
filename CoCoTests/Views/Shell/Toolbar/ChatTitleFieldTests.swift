#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ChatTitleFieldTests {

    @Test("A new name is kept on one line, an empty or unchanged one is not a name", arguments: [
        ("  Fix the build \n now ", "Fix the build   now"), ("", nil), (" \n ", nil), ("Old", nil), (" Old ", nil),
    ])
    func name(text: String, expected: String?) {
        #expect(ChatTitleField.name(from: text, replacing: "Old") == expected)
    }

    @Test("Renaming a chat changes its row and asks to be saved")
    func rename() {
        let sidebar = SidebarViewModel()
        let project = sidebar.addProject(name: "App")
        let thread  = sidebar.createThread(in: project.id, title: "Old").id
        var saves   = 0
        sidebar.onStateChanged = { saves += 1 }

        sidebar.renameThread(thread, to: "New")
        #expect(sidebar.projects.flatMap(\.threads).map(\.title) == ["New"])
        #expect(saves == 1)
    }
}
#endif
