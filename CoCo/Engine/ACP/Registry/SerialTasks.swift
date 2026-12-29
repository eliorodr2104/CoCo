/// Runs what it is given one at a time, in the order it came, so an older save never lands on a newer one.
nonisolated struct SerialTasks: Sendable {

    private var last: Task<Void, Never>?

    mutating func add(_ work: @escaping @Sendable () async -> Void) {
        last = Task { [last] in
            await last?.value
            await work()
        }
    }

    /// Waits for everything added so far.
    func finish() async {
        await last?.value
    }
}
