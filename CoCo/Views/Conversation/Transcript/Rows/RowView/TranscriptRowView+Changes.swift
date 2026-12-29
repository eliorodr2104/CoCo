#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: What the turn left to commit

    /// Shows `git` after how the turn ended, or nothing.
    func show(changes git: GitSummary?) {
        guard let git, let row, changesPlace(in: row) != nil else {
            changesLink?.removeFromSuperview()
            changesLink = nil
            placeMessageBar()
            return
        }
        let link = changesLink ?? ChangesLink(frame: .zero)
        if changesLink == nil {
            link.target = self
            link.action = #selector(showChanges)
            addSubview(link)
            changesLink = link
        }
        link.show(git, font: style.textFont(ofSize: style.captionPointSize, weight: .medium))
        placeChangesLink()
    }

    func placeChangesLink() {
        if let row, let link = changesLink, let place = changesPlace(in: row) {
            link.setFrameOrigin(CGPoint(x: place.x.rounded(), y: (place.y - link.frame.height / 2).rounded()))
        }
        placeMessageBar()
    }

    /// Right after the words that say how the turn ended, on their middle.
    private func changesPlace(in row: PreparedRow) -> CGPoint? {
        let drift = drift(of: row)
        if let footer = row.geometry.footer, row.item.turn != nil, let status = footerWords(of: row).status {
            return CGPoint(x: footer.minX + drift + status.size().width + 10, y: footer.midY)
        }
        if case .turnEnded(let status) = row.item.kind, let line = row.geometry.blockTexts.first {
            let words = status.label.size(withAttributes: [.font: style.textFont(ofSize: style.captionPointSize)])
            return CGPoint(x: line.minX + drift + words.width + 10, y: line.midY)
        }
        return nil
    }

    @objc private func showChanges() {
        guard let link = changesLink else { return }

        onShowChanges? { [weak link] in link?.origin }
    }
}
#endif
