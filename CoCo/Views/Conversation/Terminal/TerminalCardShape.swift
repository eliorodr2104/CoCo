import SwiftUI

/// The card's outline as it is uncovered from the composer up. Only its top moves: what is under it is at its full width
/// from the start, as a terminal wraps its whole scrollback anew for each width.
nonisolated struct TerminalCardShape: Shape {

    static let radius: CGFloat = 20

    /// How much of it is uncovered, from 0 to 1.
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let height  = min(rect.height, 2 * Self.radius) * (1 - progress) + rect.height * progress
        let visible = CGRect(x: rect.minX, y: rect.maxY - height, width: rect.width, height: height)
        return Path(roundedRect: visible, cornerRadius: min(Self.radius, max(height, 0) / 2), style: .continuous)
    }
}
