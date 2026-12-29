import SwiftUI

/// The light around lines somebody else has just written, from its first color to its last. Plain values, as the
/// palette's are.
nonisolated struct EditorGlow: Sendable, Hashable {

    /// Of the line around them.
    let edge: [Color.Resolved]
    /// Behind them, as clear as the code on it needs it to be.
    let fill: [Color.Resolved]
}
