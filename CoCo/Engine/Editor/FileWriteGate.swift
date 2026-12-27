import Synchronization

/// Lets one at a time at each file, in the order they came.
///
/// Whoever waits holds no thread and no lock, only a place in the line, so there is nothing to lock up. Who is at one
/// file never waits for another.
nonisolated final class FileWriteGate: Sendable {

    /// Those who wait, at each file that somebody is at.
    private let lines = Mutex<[String: [CheckedContinuation<Void, Never>]]>([:])

    func run<Value: Sendable, Failure: Error>(
        at path: String,
        _ work : () async throws(Failure) -> Value
    ) async throws(Failure) -> Value {
        await enter(path)
        defer { leave(path) }

        return try await work()
    }

    private func enter(_ path: String) async {
        await withCheckedContinuation { turn in
            let isFree = lines.withLock { lines in
                guard lines[path] != nil else {
                    lines[path] = []
                    return true
                }
                lines[path]?.append(turn)
                return false
            }
            if isFree { turn.resume() }
        }
    }

    private func leave(_ path: String) {
        let next = lines.withLock { lines -> CheckedContinuation<Void, Never>? in
            guard lines[path]?.isEmpty == false else {
                lines[path] = nil
                return nil
            }
            return lines[path]?.removeFirst()
        }
        next?.resume()
    }
}
