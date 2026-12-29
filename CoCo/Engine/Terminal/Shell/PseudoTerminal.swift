#if os(macOS)
import Darwin
import Dispatch
import Foundation
import Synchronization

/// This app's end of a terminal, and the only owner of its descriptor.
///
/// The descriptor is read and written by one channel, and asked about under the lock, which it leaves before the channel
/// may close it. So its number is never used once it can be another file's.
nonisolated final class PseudoTerminal: Sendable {

    private struct State {

        /// `nil` once closed.
        var descriptor: Int32?
        /// What the shell wrote and nobody took yet.
        var unread    : [UInt8] = []
        var isReading = false
        /// How much the read in course brought. One that ends without any is the end of all.
        var received  = 0
        var hasEnded  = false
        var reader    : CheckedContinuation<[UInt8]?, Never>?
    }

    private static let readLength = 128 * 1024
    /// Unread bytes at which the shell has to wait, as it does with any terminal that is slow to show them.
    private static let limit      = 1024 * 1024

    private let state  : Mutex<State>
    private let queue  : DispatchQueue
    private let channel: DispatchIO

    /// Takes `descriptor` over.
    init(descriptor: Int32) {
        let queue = DispatchQueue(label: "app.coco.terminal", qos: .userInitiated)
        self.queue = queue
        state      = Mutex(State(descriptor: descriptor))
        channel    = DispatchIO(type: .stream, fileDescriptor: descriptor, queue: queue) { _ in
            Darwin.close(descriptor)
        }
        channel.setLimit(lowWater: 1)
    }

    deinit {
        channel.close(flags: .stop)
    }

    /// Hangs up. What reads or writes ends with it.
    func close() {
        let isOpen = state.withLock { state in
            defer { state.descriptor = nil }
            return state.descriptor != nil
        }
        if isOpen {
            channel.close(flags: .stop)
        }
    }

    // MARK: Bytes

    /// All that was written since the last time, or waits for some; `nil` when there will be no more. For one reader.
    func output() async -> [UInt8]? {
        await withCheckedContinuation { continuation in
            let (hasOutput, output, readsOn) = state.withLock { state in
                let output = state.unread
                state.unread = []
                let hasOutput = !output.isEmpty || state.hasEnded
                if !hasOutput {
                    state.reader = continuation
                }
                return (hasOutput, output, Self.begin(&state))
            }
            if hasOutput {
                continuation.resume(returning: output.isEmpty ? nil : output)
            }
            if readsOn {
                read()
            }
        }
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        let data = bytes.withUnsafeBytes { DispatchData(bytes: $0) }
        channel.write(offset: 0, data: data, queue: queue) { _, _, _ in }
    }

    private static func begin(_ state: inout State) -> Bool {
        guard !state.isReading, !state.hasEnded, state.unread.count < limit else { return false }

        state.isReading = true
        state.received  = 0
        return true
    }

    private func read() {
        channel.read(offset: 0, length: Self.readLength, queue: queue) { [weak self] isDone, data, error in
            self?.took(data, isDone: isDone, error: error)
        }
    }

    private func took(
        _ data: DispatchData?,
        isDone: Bool,
        error : Int32
    ) {
        let bytes = data.map { [UInt8]($0) } ?? []
        let (reader, output, readsOn) = state.withLock { state in
            state.unread   += bytes
            state.received += bytes.count
            var readsOn = false
            if isDone {
                state.isReading = false
                state.hasEnded  = error != 0 || state.received == 0
            }
            guard !state.unread.isEmpty || state.hasEnded, let reader = state.reader else {
                readsOn = isDone && Self.begin(&state)
                return (nil as CheckedContinuation<[UInt8]?, Never>?, [UInt8](), readsOn)
            }
            let output = state.unread
            state.unread = []
            state.reader = nil
            readsOn = isDone && Self.begin(&state)
            return (reader, output, readsOn)
        }
        reader?.resume(returning: output.isEmpty ? nil : output)
        if readsOn {
            read()
        }
    }

    // MARK: Terminal

    func resize(to size: winsize) {
        state.withLock { state in
            guard let descriptor = state.descriptor else { return }

            var size = size
            _ = ioctl(descriptor, TIOCSWINSZ, &size)
        }
    }

    /// How the terminal treats what is typed, which tells who reads it. `nil` once closed.
    func modes() -> termios? {
        state.withLock { state in
            var modes = termios()
            guard let descriptor = state.descriptor, tcgetattr(descriptor, &modes) == 0 else { return nil }

            return modes
        }
    }
}
#endif
