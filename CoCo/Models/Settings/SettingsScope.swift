import Foundation

/// Precedence level at which a setting applies or is overridden (`COCO-008`).
nonisolated enum SettingsScope: String, Sendable, Hashable, Codable {
    case device
    case project
    case nextTurn
}
