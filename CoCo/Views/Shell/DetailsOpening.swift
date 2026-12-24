#if os(macOS)
import Foundation

/// Puts `Details` on the comparison chosen in Settings, once for each project that is opened. After that it is the
/// person's to change.
struct DetailsOpening {

    /// What it can hang on: a repository says only while it is read whether there is a branch to compare with.
    struct Moment: Equatable {
        let isPresented: Bool
        let isLoading  : Bool
        let comparisons: [GitComparison]
    }

    private var isSettled = false

    mutating func load(
        _ folder  : URL?,
        in changes: GitChangesViewModel
    ) {
        // Another project starts again from what is not committed.
        if changes.directoryURL != folder?.standardizedFileURL { isSettled = false }
        changes.load(directoryURL: folder)
    }

    /// What is shown was asked for by name, as from the diff of a chat.
    mutating func leaveAsIs() {
        isSettled = true
    }

    mutating func settle(
        on wanted : AppPreferences.DetailsComparison,
        in changes: GitChangesViewModel
    ) {
        guard !isSettled, changes.directoryURL != nil else { return }
        guard changes.comparison == .uncommitted else {
            // Someone was quicker.
            isSettled = true
            return
        }

        switch wanted {
        case .uncommitted:
            isSettled = true
        case .staged:
            isSettled = true
            changes.selectComparison(.staged)
        case .mainBranch:
            let main = changes.comparisons.first { if case .branch = $0 { true } else { false } }
            if let main {
                isSettled = true
                changes.selectComparison(main)
            } else if changes.workspace != nil, !changes.isLoading {
                // It is on that branch, or has none.
                isSettled = true
            }
        }
    }
}
#endif
