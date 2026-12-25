import Foundation

/// The same words for the update wherever it is told of.
nonisolated enum UpdateWording {

    static func size(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file))
    }

    static func percent(_ progress: Double) -> String {
        // Down, so that it is at 100 only when it is.
        "\(Int((progress * 100).rounded(.down)))%"
    }

    static func received(_ received: Int64, of total: Int64?) -> String {
        guard let total else { return size(received) }

        return "\(size(min(received, total))) of \(size(total))"
    }
}
