#if os(macOS)
import SwiftUI

/// What happened to a file, in as few words as say it: the lines that changed, or why there are none to count.
struct FileFacts: View {

    let change: GitFileChange

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(spacing: 6) {
            if let word {
                Text(word)
                    .foregroundStyle(change.status == .conflicted ? Color.red.legible(in: colorScheme, on: theme) : .secondary)
            }
            if let additions = change.additions, let deletions = change.deletions, additions + deletions > 0 {
                LineCounts(additions: additions, deletions: deletions)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .fixedSize()
    }

    private var word: String? {
        switch change.status {
        case .modified:          change.isBinary ? "binary" : nil
        case .added, .untracked: "new"
        case .deleted:           "deleted"
        case .renamed:           "renamed"
        case .conflicted:        "conflict"
        }
    }
}
#endif
