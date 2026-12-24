#if DEBUG && os(macOS)
import Foundation

/// The trunk of an open project, from under its folder to its last chat, as far as it is drawn.
nonisolated struct PrototypeTrunk: Identifiable, Equatable, Sendable {

    /// Of its project.
    let id    : UUID
    let top   : CGFloat
    let bottom: CGFloat
    /// It goes on under what is drawn. Otherwise it ends there, in nothing.
    let isCut : Bool

    static func trunks(
        in rows: [PrototypeRow],
        window : ClosedRange<CGFloat>
    ) -> [PrototypeTrunk] {
        var trunks: [PrototypeTrunk] = []
        var top   : CGFloat = 0
        for row in rows {
            switch row.content {
                case .project:
                    top = row.trunkTop
                case .chat(_, isLast: true):
                    // Not much under the last fork, so that it does not point at the next project.
                    let bottom = row.anchorY + 14
                    if bottom > window.lowerBound, top < window.upperBound {
                        trunks.append(PrototypeTrunk(
                            id    : row.projectID,
                            top   : max(top, window.lowerBound),
                            bottom: min(bottom, window.upperBound),
                            isCut : bottom > window.upperBound
                        ))
                    }
                case .chat:
                    break
            }
        }
        return trunks
    }
}
#endif
