import Foundation

/// Why a shortcut change was refused.
nonisolated enum ShortcutBindingError: Error, Sendable, Equatable, LocalizedError {

    case conflict(ShortcutAction)
    case reserved
    case missingModifier
    case notRecordable
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .conflict(let action): "Already used by \(action.title). Reset or change that one first."
        case .reserved:             "That combination is reserved by macOS or the composer."
        case .missingModifier:      "Include ⌘ or ⌃ so the shortcut does not interrupt typing."
        case .notRecordable:        "This action’s shortcut cannot be changed."
        case .saveFailed:           "The shortcut could not be saved."
        }
    }
}
