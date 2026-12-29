#if os(macOS)
import SwiftUI

/// What changed in this chat's checkout as a tree: its files, by folder where that helps.
struct ChangeTree: View {

    static let margin      : CGFloat = 18
    static let headHeight  : CGFloat = 34
    static let folderHeight: CGFloat = 30

    let changes   : GitChangesViewModel
    let comparison: GitComparison
    let card      : DiffCardModel
    let onOpen    : (URL) -> Void
    /// Opens a file in the app's own editor. Nil offers none.
    var onEdit    : ((URL) -> Void)?
    let onReveal  : (URL) -> Void

    /// Folders whose files are put away.
    @Binding
    var folded: Set<String>

    /// The file under the pointer.
    @State
    private var pointed: String?

    /// Visible height of the scroll area, to skip scrolling when every row already fits.
    @State
    private var viewportHeight: CGFloat = 0

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let groups = changes.groups(of: comparison)
        let last   = groups.last

        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    head(hasMore: !groups.isEmpty || changes.emptyNote(of: comparison) != nil)
                    ForEach(groups) { group in
                        let isFolded = folded.contains(group.id)
                        if let folder = group.folder {
                            row(of: group, named: folder, hasMore: !isFolded || group.id != last?.id)
                        }
                        if !isFolded {
                            ForEach(group.files) { file in
                                row(of: file, showsFolder: group.folder == nil, isLast: group.id == last?.id && file.id == group.files.last?.id)
                                    .id(file.path)
                            }
                        }
                    }
                    if let note = changes.emptyNote(of: comparison) { leaf(note) }
                }
                .overlay(alignment: .topLeading) { lights(on: groups) }
                .padding(.horizontal, Self.margin)
                .padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                viewportHeight = height
            }
            // Also when it was chosen over the composer, without pushing the head under the tabs when it already fits.
            .onChange(of: Self.isInSight(viewportHeight: viewportHeight) ? shown : nil) { _, path in
                guard let path,
                      Self.needsScroll(for: path, in: groups, folded: folded, viewportHeight: viewportHeight) else { return }
                withAnimation(reducesMotion ? nil : .smooth(duration: 0.24)) { scroll.scrollTo(path, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changed files")
    }

    /// The file whose lines are open.
    private var shown: String? {
        card.isOpen && changes.comparison == comparison ? changes.selectedPath : nil
    }

    /// Not while Details is closed, when the tree has a few points and would stay scrolled as in them.
    static func isInSight(viewportHeight: CGFloat) -> Bool { viewportHeight > headHeight + ChangeFileRow.height }

    // MARK: Light

    @ViewBuilder
    private func lights(on groups: [GitChangeGroup]) -> some View {
        ZStack(alignment: .topLeading) {
            if let pointed, pointed != shown, let place = Self.place(of: pointed, in: groups, folded: folded) {
                TreeLight(place: place, color: .primary.opacity(0.55), glows: false)
            }
            if let shown, let place = Self.place(of: shown, in: groups, folded: folded) {
                TreeLight(place: place, color: Color(theme.accentColorName).legible(in: colorScheme, on: theme), glows: true)
            }
        }
    }

    /// Returns whether the whole tree is taller than the scroll viewport and the chosen row may sit out of sight.
    static func needsScroll(for path: String, in groups: [GitChangeGroup], folded: Set<String>, viewportHeight: CGFloat) -> Bool {
        guard viewportHeight > 0 else { return false }
        let total = totalHeight(of: groups, folded: folded)
        guard total > viewportHeight else { return false }
        return place(of: path, in: groups, folded: folded)?.row != nil
    }

    static func totalHeight(of groups: [GitChangeGroup], folded: Set<String>) -> CGFloat {
        var height = headHeight + 14
        for group in groups {
            if group.folder != nil { height += folderHeight }
            if !folded.contains(group.id) {
                height += CGFloat(group.files.count) * ChangeFileRow.height
            }
        }
        return height
    }

    /// Every kind of row has a height of its own, so this is known without laying them out.
    static func place(of path: String, in groups: [GitChangeGroup], folded: Set<String>) -> TreePlace? {
        var top    = headHeight
        var fork   = headHeight / 2
        var radius = TreePath.head
        for group in groups {
            if group.folder != nil {
                fork   = top + folderHeight / 2
                radius = TreePath.knot
                top   += folderHeight
            }
            let index = group.files.firstIndex { $0.path == path }
            if folded.contains(group.id) {
                if index != nil { return TreePlace(fork: fork, radius: radius, row: nil) }
            } else {
                if let index { return TreePlace(fork: fork, radius: radius, row: top + (CGFloat(index) + 0.5) * ChangeFileRow.height) }
                top += CGFloat(group.files.count) * ChangeFileRow.height
            }
        }
        return nil
    }

    // MARK: Rows

    private func head(hasMore: Bool) -> some View {
        let count    = changes.files(of: comparison).count
        let reviewed = changes.comparison == comparison ? changes.reviewedCount : 0

        return HStack(spacing: 0) {
            TreeRail(kind: .head(hasMore: hasMore))
            Text(changes.headerBranchTitle)
                .font(.system(size: 13, weight: .semibold))
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if reviewed > 0 {
                Text("\(reviewed) of \(count) reviewed")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .lineLimit(1)
        .frame(height: Self.headHeight)
        .contentShape(Rectangle())
        .contextMenu {
            Group {
                Button("Refresh", systemImage: "arrow.clockwise", action: changes.refresh)
                if let root = changes.workspace?.rootURL {
                    Button("Reveal in Finder", systemImage: "folder") { onReveal(root) }
                }
            }
            .menuIcons()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func leaf(_ words: String) -> some View {
        HStack(spacing: 0) {
            TreeRail(kind: .leaf(isLast: true))
            Text(words)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(height: ChangeFileRow.height)
    }

    private func row(of group: GitChangeGroup, named folder: String, hasMore: Bool) -> some View {
        let isFolded = folded.contains(group.id)

        return HStack(spacing: 0) {
            TreeRail(kind: .fork(hasMore: hasMore))
            Text(folder)
                .foregroundStyle(.secondary)
                .truncationMode(.head)
            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isFolded ? 0 : 90))
                .padding(.leading, 5)
            Spacer(minLength: 8)
            if isFolded {
                LineCounts(additions: group.additions, deletions: group.deletions)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .frame(height: Self.folderHeight)
        .contentShape(Rectangle())
        .onTapGesture { fold(group) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder)
        .accessibilityValue(isFolded ? "Collapsed" : "Expanded")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { fold(group) }
    }

    private func fold(_ group: GitChangeGroup) {
        withAnimation(reducesMotion ? nil : .smooth(duration: 0.2)) {
            if folded.remove(group.id) == nil { folded.insert(group.id) }
        }
    }

    private func row(of file: GitFileChange, showsFolder: Bool, isLast: Bool) -> some View {
        ChangeFileRow(
            change     : file,
            showsFolder: showsFolder,
            isShown    : file.path == shown,
            isReviewed : changes.isReviewed(file),
            progress   : changes.progress(of: file),
            isLast     : isLast,
            onHover    : { isOver in
                // The row the pointer goes to can say so before the one it leaves.
                if isOver { pointed = file.path } else if pointed == file.path { pointed = nil }
            },
            onPress    : { words in card.press(file, of: changes, from: words) }
        )
        .contextMenu { menu(for: file).menuIcons() }
    }

    @ViewBuilder
    private func menu(for change: GitFileChange) -> some View {
        Button(
            changes.isReviewed(change) ? "Mark as Not Reviewed" : "Mark as Reviewed",
            systemImage: changes.isReviewed(change) ? "circle" : "checkmark.circle"
        ) {
            changes.toggleReviewed(change)
        }
        .disabled(!changes.canReview(change))
        if let file = changes.url(of: change) {
            Divider()
            if let onEdit {
                Button("Open in Editor", systemImage: "square.and.pencil") { onEdit(file) }
                    .disabled(change.status == .deleted)
            }
            Button("Open", systemImage: "arrow.up.forward.square") { onOpen(file) }
                .disabled(change.status == .deleted)
            Button("Reveal in Finder", systemImage: "folder") { onReveal(file) }
                .disabled(change.status == .deleted)
            Button("Copy Path", systemImage: "document.on.document") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.path(percentEncoded: false), forType: .string)
            }
        }
    }
}
#endif
