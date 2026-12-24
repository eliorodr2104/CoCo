#if os(macOS)
import AppKit

extension TranscriptController {

    // MARK: Sent message flight

    /// Holds the next message of the person's that arrives: its row is laid out where it will stay but
    /// not drawn, and `onHeldBubble` reports where its bubble is, until `releaseHeld(_:)` shows it.
    func holdNextSent() {
        holdsNextSent = true
    }

    /// Stops waiting for a sent message and shows any held row at once.
    func cancelHold() {
        holdsNextSent = false
        heldMessages.forEach(releaseHeld)
    }

    /// Shows a held row again, fading it in beneath the flight that landed on it.
    func releaseHeld(_ id: UUID) {
        guard heldMessages.remove(id) != nil else { return }

        for indexPath in collectionView.indexPathsForVisibleItems()
        where rows.indices.contains(indexPath.item) && rows[indexPath.item].item.messageID == id {
            guard let cell = collectionView.item(at: indexPath) as? TranscriptCell else { continue }

            cell.isHeld = false
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue   = 1
            fade.duration  = BubbleFlight.crossFade
            cell.view.layer?.add(fade, forKey: "flight.landing")
        }
    }

    /// Takes the person's message among the rows `update` inserted as the held one, when a send asked
    /// for it, and returns whether it did.
    func holdSent(in update: TranscriptUpdate) -> Bool {
        guard holdsNextSent else { return false }

        let sent = update.inserted.first { index in
            if case .personMessage = rows[index].item.kind { true } else { false }
        }
        guard let sent, let id = rows[sent].item.messageID else { return false }

        holdsNextSent = false
        heldMessages.insert(id)
        return true
    }

    /// Reports where each held bubble now is, with a picture of it as its row draws it: of what is in sight, as a
    /// message can be of any length.
    func reportHeld() {
        // SwiftUI's global space runs down from the top of the window's frame, title bar included.
        guard !heldMessages.isEmpty, let onHeldBubble,
              let windowHeight = collectionView.window?.frame.height
        else { return }

        for indexPath in collectionView.indexPathsForVisibleItems() where rows.indices.contains(indexPath.item) {
            let row = rows[indexPath.item]
            guard let id = row.item.messageID, heldMessages.contains(id),
                  let cell = collectionView.item(at: indexPath) as? TranscriptCell
            else { continue }

            let surface  = row.geometry.surface.intersection(cell.rowView.visibleRect)
            guard !surface.isEmpty else { continue }

            let inWindow = cell.rowView.convert(surface, to: nil)
            let frame    = CGRect(
                x     : inWindow.minX,
                y     : windowHeight - inWindow.maxY,
                width : inWindow.width,
                height: inWindow.height
            )
            guard let picture = cell.rowView.bitmapImageRepForCachingDisplay(in: surface) else { continue }

            // A held row draws nothing at no opacity, even into a picture, so it is opaque just while it is pictured.
            // Nothing renders in between, as the opacity is back before this pass ends.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            cell.view.alphaValue = 1
            cell.rowView.cacheDisplay(in: surface, to: picture)
            cell.view.alphaValue = 0
            CATransaction.commit()
            let image = NSImage(size: surface.size)
            image.addRepresentation(picture)
            onHeldBubble(id, frame, image)
        }
    }
}
#endif
