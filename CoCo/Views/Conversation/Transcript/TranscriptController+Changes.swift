#if os(macOS)
import AppKit

extension TranscriptController {

    /// Puts what is not committed at the end of the chat's last turn and nowhere else: it is of the whole checkout as
    /// it is now, and not of what that turn did.
    func placeChanges() {
        for path in collectionView.indexPathsForVisibleItems() {
            if let cell = collectionView.item(at: path) as? TranscriptCell { showChanges(in: cell, at: path.item) }
        }
    }

    func showChanges(in cell: TranscriptCell, at index: Int) {
        let git = index == rows.count - 1 && uncommitted?.isDirty == true ? uncommitted : nil
        guard git != nil || cell.rowView.changesLink != nil else { return }

        cell.rowView.onShowChanges = { [weak self] words in self?.onShowChanges?(words) }
        cell.rowView.show(changes: git)
    }
}
#endif
