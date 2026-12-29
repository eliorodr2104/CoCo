#if os(macOS)
import SwiftUI

/// In the place of a file, while none is open: finds one in the project, and has the last ones at hand.
struct EditorQuickOpen: View {

    // ponytail: more than these are found by typing more, and not by scrolling.
    private static let limit = 50

    let session: EditorSession

    /// Looks through the files as the sidebar does, and leaves the words that are typed there alone.
    @State
    private var finder: FileTreeModel

    @FocusState
    private var isFocused: Bool

    init(session: EditorSession) {
        self.session = session
        _finder      = State(initialValue: FileTreeModel(folder: session.folder))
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
                heading   : isSearching ? nil : "Recently Opened",
                items     : items,
                extra     : isSearching && finder.results?.isEmpty == true ? nothing : nil,
                onSubmit  : { item in
                    if let item { session.open(URL(filePath: item.id, directoryHint: .notDirectory)) }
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
            if !(NSApplication.shared.keyWindow?.firstResponder is NSTextView) { isFocused = true }
            await session.loadRecents()
            await finder.load()
        }
        .onDisappear(perform: finder.rest)
    }

    private var items: [SpotlightItem] {
        guard isSearching else {
            return session.recents.map { Self.item($0.path, in: ($0.relativePath as NSString).deletingLastPathComponent) }
        }

        return (finder.results ?? []).prefix(Self.limit).map { Self.item($0.node.path, in: $0.folder) }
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
