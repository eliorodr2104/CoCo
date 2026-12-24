import Foundation

/// The trunk of an open group, from under its folder to its last chat, as far as it is drawn.
nonisolated struct SidebarTrunk: Identifiable, Equatable, Sendable {

    /// Of its group.
    let id    : UUID
    let top   : CGFloat
    let bottom: CGFloat
    /// It goes on under what is drawn. Otherwise it ends there, in nothing.
    let isCut : Bool

    static func trunks(
        in rows: [SidebarRow],
        window : ClosedRange<CGFloat>
    ) -> [SidebarTrunk] {
        var trunks: [SidebarTrunk] = []
        var top   : CGFloat = 0
        for row in rows {
            switch row.content {
                case .group:
                    top = row.trunkTop
                case .chat(_, _, isLast: true):
                    // Not much under the last fork, so that it does not point at the next project.
                    let bottom = row.anchorY + 14
                    if bottom > window.lowerBound, top < window.upperBound {
                        trunks.append(SidebarTrunk(
                            id    : row.groupID,
                            top   : max(top, window.lowerBound),
                            bottom: min(bottom, window.upperBound),
                            isCut : bottom > window.upperBound
                        ))
                    }
                case .chat, .note:
                    break
            }
        }
        return trunks
    }
}
