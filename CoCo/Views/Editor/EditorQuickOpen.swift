#if os(macOS)
import SwiftUI

/// In the place of a file, while none is open: finds one in the project, and has the last ones at hand.
struct EditorQuickOpen: View {

    // ponytail: more than these are found by typing more, and not by scrolling.
    private static let limit = 50

    let session       : EditorSession
    /// Opens what the editor has no text of in the app the system has for it.
    let onOpen        : (URL) -> Void
    let isKeyboardFree: () -> Bool

    /// Looks through the files as the sidebar does, and leaves the words that are typed there alone.
    @State
    private var finder: FileTreeModel

    @FocusState
    private var isFocused: Bool

    init(
        session       : EditorSession,
        onOpen        : @escaping (URL) -> Void,
        isKeyboardFree: @escaping () -> Bool
    ) {
        self.session        = session
        self.onOpen         = onOpen
        self.isKeyboardFree = isKeyboardFree
        _finder             = State(initialValue: FileTreeModel(folder: session.folder))
    }

    private var isSearching: Bool { !finder.query.allSatisfy(\.isWhitespace) }

    var body: some View {
        GeometryReader { pane in
            SpotlightPalette(
                text      : $finder.query,
                focus     : $isFocused,
                symbolName: "magnifyingglass",
                prompt    : "Search project files",
                label     : "Open a file",
                items     : items,
                extra     : isSearching && finder.results?.isEmpty == true ? nothing : nil,
                onSubmit  : { item in
                    if let item { open(item) }
                },
                onDismiss : {
                    // Back to the bar first, and then out of it.
                    if finder.query.isEmpty { isFocused = false } else { finder.query = "" }
                }
            )
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)
            // It stays where it is as what is under it grows.
            .padding(.top, pane.size.height * 0.24)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onChange(of: session.tree.showsHidden, initial: true) { finder.showsHidden = session.tree.showsHidden }
        .task {
            // Whoever writes to an agent goes on with that.
            if isKeyboardFree() { isFocused = true }
            await session.loadOffers()
        }
        // Not before there is something to look for: going to the files is to cost nothing here.
        .task(id: isSearching) {
            if isSearching { await finder.load() }
        }
        .onDisappear(perform: finder.rest)
    }

    private var items: [SpotlightItem] {
        guard isSearching else {
            return Self.items(session.recents, under: "Recently Opened") + Self.items(session.suggestions, under: "Suggested")
        }

        return (finder.results ?? []).prefix(Self.limit).map { Self.item($0.node.path, in: $0.folder) }
    }

    private func open(_ item: SpotlightItem) {
        if FileTreeReader.isXcodePackage(item.title) {
            onOpen(URL(filePath: item.id, directoryHint: .isDirectory))
        } else {
            session.open(URL(filePath: item.id, directoryHint: .notDirectory))
        }
    }

    private static func items(_ files: [ProjectFile], under heading: String) -> [SpotlightItem] {
        files.enumerated().map { index, file in
            var item     = Self.item(file.path, in: (file.relativePath as NSString).deletingLastPathComponent)
            item.heading = index == 0 ? heading : nil
            return item
        }
    }

    private static func item(_ path: String, in folder: String) -> SpotlightItem {
        let icon = FileExtensionIcon.spec(forExtension: (path as NSString).pathExtension)
        return SpotlightItem(
            id        : path,
            title     : (path as NSString).lastPathComponent,
            detail    : folder,
            symbolName: icon.symbolName,
            colorName : icon.colorName
        )
    }

    private var nothing: AnyView {
        AnyView(
            Text("No matching files")
                .font(.system(size: 12.5))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        )
    }
}
#endif
