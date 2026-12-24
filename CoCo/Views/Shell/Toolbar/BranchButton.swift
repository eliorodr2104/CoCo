#if os(macOS)
import SwiftUI

/// The branch and what is not committed on it, which open the changes.
struct BranchButton: View {

    let git       : GitSummary
    let showsLines: Bool
    let action    : (_ words: @escaping () -> QuoteOrigin?) -> Void

    @State
    private var isHovered = false

    var body: some View {
        DiffLink(action: action) {
            HStack(spacing: 6) {
                Text(git.branch)
                    .foregroundStyle(isHovered ? .primary : .secondary)
                if git.countsLines, showsLines {
                    LineCounts(additions: git.additions, deletions: git.deletions)
                } else if git.isDirty, !git.countsLines {
                    Circle()
                        .fill(.secondary)
                        .frame(width: 5, height: 5)
                        .accessibilityLabel("Changes not committed")
                }
            }
        }
        .onHover { isHovered = $0 }
        .help(git.isDirty ? "Show what is not committed on \(git.branch)" : "\(git.branch) has nothing to commit")
        .accessibilityHint("Shows the changes")
    }
}
#endif
