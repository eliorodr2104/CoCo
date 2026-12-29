#if os(macOS)
/// What the light on the composer's rim is telling.
nonisolated struct ComposerRim: Equatable, Sendable {

    /// An answer is running: the rim stays lit beside Stop, and breathes.
    var isLit: Bool = false
    /// The agent waits for a permission: the whole rim is warm until it has an answer.
    var isAsking: Bool = false
    /// Messages sent so far. Each one sets a wave off from the send button.
    var sends: Int = 0
    /// Tools started so far. Each one sends a short run through the arc.
    var tools: Int = 0
    /// Steered messages taken in by the glass so far. Each one leaves a faint pulse.
    var intakes: Int = 0
}
#endif
