import Foundation

/// Prepared row bundle built off the main thread and consumed by `TranscriptCell`.
nonisolated struct PreparedRow: Sendable {
    let item: TranscriptItem
    let text: PreparedText
    let geometry: RowGeometry
}
