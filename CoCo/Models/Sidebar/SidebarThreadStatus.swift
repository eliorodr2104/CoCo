import Foundation

/// SidebarThreadStatus represents the execution state displayed on a sidebar thread row.
nonisolated enum SidebarThreadStatus: String, Sendable, CaseIterable, Codable, Identifiable {

    case idle
    case working
    case finished
    case waiting
    case error

    var id: String { rawValue }

    var title: String {
        switch self {
            case .idle:
                "Idle"
            case .working:
                "Working"
            case .finished:
                "Finished"
            case .waiting:
                "Waiting for input"
            case .error:
                "Error"
        }
    }

    /// SF Symbol shown on the trailing edge of a sidebar thread row.
    var symbolName: String {
        switch self {
            case .idle:
                "smallcircle.circle"
            case .working:
                "hammer"
            case .finished:
                "checkmark.circle"
            case .waiting:
                "exclamationmark.bubble.fill"
            case .error:
                "xmark.circle.fill"
        }
    }
}
