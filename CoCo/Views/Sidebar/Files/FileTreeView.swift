#if os(macOS)
import SwiftUI

/// The project's files in the sidebar, in the place of the chats. Only the rows on screen exist, each at the place it was
/// given with the list, as the chats' do.
struct FileTreeView: View {

    private static let band: CGFloat = 240

    let session       : EditorSession
    let project       : String
    let toolbar       : ChatToolbarModel
    /// Whether its tab is only for a look, as after one click, comes with it, and whether the list is to go to it.
    let onOpen        : (URL, _ isTransient: Bool, _ revealsInTree: Bool) -> Void
    let onReveal      : (URL) -> Void
    /// Links the project to its folder, once it is not where it was.
    let onChooseFolder: () -> Void

    @State
    private var position: ScrollPosition

    @State
    private var menu: FileTreeMenuModel

    /// The part of the list that is drawn, in bands so that scrolling does not ask for it at each step.
    @State
    private var bands = 0 ... 4

    /// How much of the list can be seen. Nothing before it is laid out.
    @State
    private var viewport: CGFloat = 0

    @Environment(\.editorPreferences)
    private var preferences

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var tree: FileTreeModel { session.tree }

    init(
        session       : EditorSession,
        project       : String,
        toolbar       : ChatToolbarModel,
        onOpen        : @escaping (URL, _ isTransient: Bool, _ revealsInTree: Bool) -> Void,
        onReveal      : @escaping (URL) -> Void,
        onChooseFolder: @escaping () -> Void,
        git           : GitWorkspaceService? = nil,
        onShowChanges : @escaping (String) -> Void = { _ in },
        onGitChanged  : @escaping () -> Void = {}
    ) {
        self.session        = session
        self.project        = project
        self.toolbar        = toolbar
        self.onOpen         = onOpen
        self.onReveal       = onReveal
        self.onChooseFolder = onChooseFolder
        _position           = State(initialValue: ScrollPosition(y: session.tree.offset))
        _menu               = State(initialValue: FileTreeMenuModel(
            session: session, git: git, onOpen: { onOpen($0, false, true) }, onShowChanges: onShowChanges, onGitChanged: onGitChanged
        ))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                FileTreeHeader(project: project, toolbar: toolbar)
                list
            }
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.bottom, SidebarMetrics.margin)
        }
        .scrollPosition($position)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            tree.offset = max(offset, 0)
        }
        .onScrollGeometryChange(for: ClosedRange<Int>.self) { geometry in
            let top    = max(geometry.visibleRect.minY, 0)
            let bottom = max(geometry.visibleRect.maxY, top)
            return Int(top / Self.band) ... Int(bottom / Self.band)
        } action: { _, shown in
            bands = max(shown.lowerBound - 1, 0) ... shown.upperBound + 1
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        } action: { _, height in
            viewport = height
        }
        .overlay { note }
        .onChange(of: viewport > 0 && tree.results == nil ? tree.revealed : nil, initial: true) { _, path in
            if let path { bringIntoSight(path) }
        }
        .onChange(of: menu.draft?.node.path) {
            if let draft { bringIntoSight(line: draft.index) }
        }
        .task {
            await tree.load()
            await menu.refresh()
        }
        // The pointer comes over the list before anything in it is right-clicked.
        .onHover { isOver in
            if isOver { Task { await menu.refresh() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task {
                await tree.load()
                await menu.refresh()
            }
        }
        .onDisappear(perform: tree.rest)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Files of \(project)")
    }

    // MARK: The list

    /// A line of the tree, or a file that was found.
    private struct Line: Identifiable {

        let index : Int
        let row   : FileTreeRow
        let folder: String?

        var id: String { row.id }
    }

    /// The row of what is being named, which is in the tree and not in what is found.
    private var draft: (index: Int, row: FileTreeRow)? {
        tree.results == nil ? menu.draftLine(in: tree.rows) : nil
    }

    private var count: Int { tree.results?.count ?? tree.rows.count + (draft == nil ? 0 : 1) }

    private var lines: [Line] {
        let first = min(max(Int((CGFloat(bands.lowerBound) * Self.band - SidebarRow.headerHeight) / FileTreeRowView.height), 0), count)
        let last  = min(Int(CGFloat(bands.upperBound + 1) * Self.band / FileTreeRowView.height), count)
        let draft = draft
        return (first ..< max(last, first)).map { index in
            if let results = tree.results {
                let row = FileTreeRow(node: results[index].node, trunks: [], isExpanded: false)
                return Line(index: index, row: row, folder: results[index].folder)
            }
            guard let draft else { return Line(index: index, row: tree.rows[index], folder: nil) }
            guard index != draft.index else { return Line(index: index, row: draft.row, folder: nil) }

            var row = tree.rows[index < draft.index ? index : index - 1]
            // A file with the draft under it is not the last of its folder.
            if index == draft.index - 1, !row.node.isFolder, !row.trunks.isEmpty {
                row = FileTreeRow(node: row.node, trunks: row.trunks.dropLast() + [true], isExpanded: false)
            }
            return Line(index: index, row: row, folder: nil)
        }
    }

    private var list: some View {
        let height   = CGFloat(count) * FileTreeRowView.height
        let selected = session.active?.path
        let lights   = session.lights

        return ZStack(alignment: .topLeading) {
            ForEach(lines) { line in
                FileTreeRowView(
                    row       : line.row,
                    folder    : line.folder,
                    isSelected: menu.path(of: line.row.node) == selected,
                    light     : Self.light(of: line.row, among: lights),
                    onPress   : { press(line.row.node) },
                    // The first may have taken the tab that was shown, which is given back.
                    onSecondClick: {
                        session.separateGlance(at: URL(filePath: line.row.node.path))
                        press(line.row.node)
                    },
                    onGlance  : { press(line.row.node, isTransient: !preferences.opensTabsWithOneClick) },
                    menu      : FileTreeContextMenu(
                        node    : line.row.node,
                        model   : menu,
                        onOpen  : { onOpen(URL(filePath: line.row.node.path), false, true) },
                        onReveal: { onReveal(URL(filePath: line.row.node.path)) }
                    )
                )
                .offset(y: CGFloat(line.index) * FileTreeRowView.height)
                .transition(menu.isSwapping(line.row.node.path) ? .identity : .opacity.animation(.easeOut(duration: 0.12)))
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.26), value: count)
    }

    /// Of the agent at a file, or of the last one at any in a folder that is closed.
    static func light(of row: FileTreeRow, among lights: [String: HunkGlow.Light]) -> HunkGlow.Light? {
        guard !lights.isEmpty, row.node.isFolder else { return lights[row.node.path] }

        return row.isExpanded ? nil : lights.filter { $0.key.hasPrefix("\(row.node.path)/") }.values.max { $0.number < $1.number }
    }

    private func press(_ node: FileTreeNode, isTransient: Bool = false) {
        guard !node.isFolder else { return tree.toggle(node) }

        // The row is under the pointer, and stays there for a second click. The list goes to one that was searched for
        // once all of it is back.
        onOpen(URL(filePath: node.path), isTransient, tree.results != nil)
    }

    /// Goes to a file that is out of sight, and leaves the list alone for one that is not.
    private func bringIntoSight(_ path: String) {
        tree.finishReveal()
        guard let index = tree.rows.firstIndex(where: { $0.node.path == path }) else { return }

        bringIntoSight(line: index)
    }

    private func bringIntoSight(line index: Int) {
        let middle = SidebarRow.headerHeight + (CGFloat(index) + 0.5) * FileTreeRowView.height
        guard middle < tree.offset || middle > tree.offset + viewport else { return }

        withAnimation(reducesMotion ? nil : .smooth(duration: 0.3)) {
            position.scrollTo(y: max(middle - viewport / 2, 0))
        }
    }

    // MARK: Where there is no list

    @ViewBuilder
    private var note: some View {
        if tree.phase == .missing {
            SidebarFolderNote(words: "Project folder not found", onChooseFolder: onChooseFolder)
        } else if let results = tree.results, results.isEmpty {
            words("No matching files")
        } else if tree.phase == .ready, tree.results == nil, tree.rows.isEmpty {
            words("No files yet")
        }
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(SidebarInk.quiet)
    }
}
#endif
