import Foundation

/// How fast a display can go, and which of the two kinds Apple makes that is like.
nonisolated struct DisplayRate: Equatable, Sendable {

    enum Tier: Int, CaseIterable {
        case retina    = 60
        case proMotion = 120

        /// In Apple's words.
        var title: String {
            switch self {
            case .retina:    "Retina"
            case .proMotion: "ProMotion"
            }
        }
    }

    let rate: Int

    /// The nearer one, as other makers have rates of their own.
    var tier: Tier { rate < 90 ? .retina : .proMotion }
}
