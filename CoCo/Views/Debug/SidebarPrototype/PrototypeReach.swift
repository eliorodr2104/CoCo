#if DEBUG && os(macOS)
import SwiftUI

/// Why a chat has a branch at rest, the first that is true: what goes on in it, then that it is open.
nonisolated enum PrototypeReach: Equatable, Sendable {

    case none
    case selected
    case unread
    case working
    case waiting
    case failed

    init(
        thread    : SidebarThread,
        isSelected: Bool
    ) {
        self = switch thread.status {
            case .working: .working
            case .waiting: .waiting
            case .error  : .failed
            case .idle, .finished:
                thread.hasUnreadReply ? .unread : isSelected ? .selected : .none
        }
    }

    func color(in theme: CoCoTheme) -> Color {
        switch self {
            case .none, .selected, .unread, .working: Color(theme.accentColorName)
            case .waiting                           : .orange
            case .failed                            : .red
        }
    }

    /// Where the branch stops: on the edge of its node, or under the words when there is none.
    var endX: CGFloat {
        switch self {
            case .none, .selected : PrototypeBranch.nodeX + 2
            case .unread, .working: PrototypeBranch.nodeX - PrototypeNode.radius
            case .waiting         : PrototypeBranch.nodeX - PrototypeNode.lozenge
            case .failed          : PrototypeBranch.nodeX - PrototypeNode.radius
        }
    }

    /// The branch of a chat that failed does not get there.
    var length: CGFloat {
        self == .failed ? 0.66 : 1
    }
}
#endif
