#if os(macOS)
import SwiftUI

/// A commit: its place among the lanes, what it says, and the branches, tags and worktrees that stand on it.
struct CommitRow: View {

    static let height: CGFloat = 46

    let graph    : GitGraph
    let index    : Int
    /// The branch under the pointer and the rows it runs past.
    let lit      : (lane: Int, rows: Range<Int>)?
    let isPointed: Bool

    @Environment(\.cocoTheme)
    private var theme

    private var row: GitGraph.Row { graph.rows[index] }

    var body: some View {
        let commit = row.commit

        HStack(spacing: 0) {
            CommitLanes(graph: graph, index: index, lit: lit, isPointed: isPointed)
                .equatable()
                .frame(width: GitGraphMetrics.indent(graph))

            VStack(alignment: .leading, spacing: 4) {
                Text(commit.subject)
                    .font(.system(size: 13, weight: commit.isHead ? .semibold : .regular))
                    .truncationMode(.tail)
                HStack(spacing: 6) {
                    ForEach(commit.refs.prefix(2), id: \.self, content: chip)
                    if commit.refs.count > 2 {
                        Text("+\(commit.refs.count - 2)")
                            .help(commit.refs.dropFirst(2).map(\.name).joined(separator: "\n"))
                    }
                    Text(commit.hash.prefix(7))
                        .font(.system(size: 11, design: .monospaced))
                        .fixedSize()
                    if let date = commit.date {
                        Text(date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                            .layoutPriority(-1)
                    }
                    if commit.refs.isEmpty, !commit.author.isEmpty {
                        Text(commit.author)
                            .truncationMode(.tail)
                            .layoutPriority(-2)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(commit.subject)
        .accessibilityValue(help)
    }

    private var help: String {
        let commit = row.commit
        return [
            String(commit.hash.prefix(10)),
            commit.author,
            commit.date?.formatted(date: .abbreviated, time: .shortened) ?? "",
            commit.isHead ? "This checkout is here" : "",
            commit.isUnpushed ? "Not on any remote yet" : "",
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func chip(_ ref: GitHistory.Ref) -> some View {
        let ink = Color(nsColor: TranscriptColors.lane(row.lane, theme: theme))

        return HStack(spacing: 3) {
            switch ref.kind {
            case .tag:                  Image(systemName: "tag")
            case .worktree:             Image(systemName: "folder")
            case .branch, .remote:      EmptyView()
            }
            Text(ref.name)
                .truncationMode(.middle)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(ref.kind == .remote || ref.kind == .tag ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .padding(.horizontal, 6)
        .frame(height: 17)
        .background(ink.opacity(ref.kind == .remote || ref.kind == .tag ? 0.08 : 0.2), in: Capsule())
        .help(ref.worktree.map { "\(ref.name), checked out in \($0)" } ?? ref.name)
    }
}
#endif
