/// Finds the moment a press on a Force Touch trackpad becomes a deep one, from the stages the system tells of it.
nonisolated struct DeepPress: Sendable {

    private var stage       = 0
    private var beganInside = false

    /// Takes the next stage of the press: 0 let go, 1 a click, 2 a deep press. True once in a press, and only for one
    /// that began in the same place.
    mutating func reaches(
        _ next  : Int,
        isInside: Bool
    ) -> Bool {
        if stage == 0 { beganInside = isInside }
        stage = next
        guard next >= 2, beganInside, isInside else { return false }

        beganInside = false
        return true
    }
}
