#if os(macOS)
import SwiftUI

/// The latest commits of the repository under each other, beside the lines that join them: a lane for each branch,
/// as in the transcript's own drawing of a log.
struct CommitTree: View {

    let changes: GitChangesViewModel
    /// Begins a worktree from a commit.
    let onBranch: (GitHistory.Commit) -> Void

    /// The commit under the pointer, by its place.
    @State
    private var pointed: Int?

    var body: some View {
        if let graph = changes.graph, !graph.rows.isEmpty {
            // The branch of the commit under the pointer stands out from the others.
            let lit = pointed.flatMap { graph.rows.indices.contains($0) ? (lane: graph.rows[$0].lane, rows: graph.branch(of: $0)) : nil }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(graph.rows.indices, id: \.self) { index in
                        CommitRow(
                            graph    : graph,
                            index    : index,
                            lit      : lit,
                            isPointed: pointed == index
                        )
                        .onHover { isOver in
                            if isOver { pointed = index } else if pointed == index { pointed = nil }
                        }
                        .contextMenu { menu(for: graph.rows[index].commit).menuIcons() }
                    }
                }
                .padding(.horizontal, ChangeTree.margin)
                .padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Commits")
        } else if let error = changes.graphError {
            InspectorNote(symbol: "exclamationmark.triangle", title: "Can’t read the commits", message: error)
        } else if changes.workspace?.isUnborn == true || changes.graph != nil {
            InspectorNote(symbol: "point.topleft.down.to.point.bottomright.curvepath", title: "No commits yet", message: "The first one shows here")
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private func menu(for commit: GitHistory.Commit) -> some View {
        Button("New Worktree from Here…", systemImage: "arrow.triangle.branch") { onBranch(commit) }
        Divider()
        Button("Copy Hash", systemImage: "number") { copy(commit.hash) }
        Button("Copy Message", systemImage: "document.on.document") { copy(commit.subject) }
    }

    private func copy(_ words: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(words, forType: .string)
    }
}
#endif
