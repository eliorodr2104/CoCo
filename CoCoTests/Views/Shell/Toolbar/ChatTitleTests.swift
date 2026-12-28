#if os(macOS)
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct ChatTitleTests {

    @Test("The name and the branch are 8 points further in than they were, and the room is taken off the title's own")
    func leading() async {
        #expect(ChatTitle.leading >= 6 + 8)

        let toolbar = ChatToolbarModel(service: GitWorkspaceService())
        let title   = NSHostingView(rootView: ChatTitle(
            title         : "A name longer than its place",
            project       : "P",
            git           : nil,
            toolbar       : toolbar,
            onRename      : nil,
            onChooseFolder: nil,
            onOpenGit     : { _ in }
        ).fixedSize())
        let words = NSHostingView(rootView: Text("A name longer than its place").font(.system(size: 13, weight: .semibold)).fixedSize())
        #expect(abs(title.fittingSize.width - words.fittingSize.width - ChatTitle.leading - ChatTitle.trailing) <= 1)

        // The narrowest pane there is still has all of it: the words, their margins and the chat's buttons.
        let width = toolbar.titleWidth
        toolbar.place(in: CGRect(x: 272, y: 0, width: 600, height: 700))
        // It is told after the layout its pane is in.
        await Task.yield()
        #expect(toolbar.titleWidth != width)
        #expect(toolbar.titleWidth + ChatTitle.leading + ChatTitle.trailing + 118 <= 600)
    }
}
#endif
