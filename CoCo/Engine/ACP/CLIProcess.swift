#if os(macOS)
import Darwin
import Foundation
import Synchronization

/// Runs a command line tool without ever blocking the actor that reads it.
nonisolated final class CLIProcess: CLIRunning {

    private struct State {
        var buffer     = Data()
        var diagnostics = Data()
        var hasAllDiagnostics = false
        var isStopping = false
    }

    private static let maximumDiagnosticsBytes = 8 * 1024

    let lines: AsyncStream<Data>

    private let process = Process()
    private let yield  : AsyncStream<Data>.Continuation
    private let exit   : AsyncStream<Int32>
    private let state  = Mutex(State())
    private let waiter : Task<Int32, Never>

    init(_ command: CLICommand) throws(ACPError) {
        (lines, yield) = AsyncStream.makeStream()
        let (exit, exited) = AsyncStream<Int32>.makeStream()
        self.exit = exit
        waiter = Task.detached {
            for await status in exit { return status }
            return -1
        }

        let output = Pipe()
        let errors = Pipe()
        let input  = command.input.map { _ in Pipe() }
        process.executableURL       = URL(fileURLWithPath: command.executable)
        process.arguments           = command.arguments
        process.currentDirectoryURL = URL(fileURLWithPath: command.directory)
        process.environment         = command.environment
        // An inherited one would leave a tool that reads it waiting for more of the prompt.
        process.standardInput       = input ?? FileHandle.nullDevice
        process.standardOutput      = output
        process.standardError       = errors
        process.terminationHandler  = { process in
            exited.yield(process.terminationStatus)
            exited.finish()
        }

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            }
            self?.receive(chunk)
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            }
            self?.state.withLock { state in
                state.diagnostics       = Data((state.diagnostics + chunk).suffix(Self.maximumDiagnosticsBytes))
                state.hasAllDiagnostics = chunk.isEmpty
            }
        }

        do {
            try process.run()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            exited.finish()
            yield.finish()
            throw .transportFailed(error.localizedDescription)
        }
        if let input, let data = command.input {
            Self.feed(data, to: input.fileHandleForWriting)
        }
    }

    /// Writes on a thread of its own: a pipe holds little, and the rest waits for the tool to read.
    private static func feed(_ data: Data, to handle: FileHandle) {
        // A tool that ends without reading must not end CoCo with it.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        DispatchQueue.global(qos: .userInitiated).async {
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
    }

    func result() async -> (status: Int32, diagnostics: String) {
        let status = await waiter.value
        // Its last words can arrive just after its exit. Something it left running may keep them open.
        for _ in 0..<20 where !state.withLock({ $0.hasAllDiagnostics }) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let text   = state.withLock { String(decoding: $0.diagnostics, as: UTF8.self) }
        return (status, text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Asks first, so the tool can end its own work and save its session, and insists when it takes
    /// too long. `Process` puts the tool at the head of its own group, which is signalled whole.
    func stop() async {
        let isFirst = state.withLock { state in
            defer { state.isStopping = true }
            return !state.isStopping
        }
        yield.finish()
        if isFirst {
            await Self.end(process, waiter: waiter)
        } else {
            _ = await waiter.value
        }
    }

    /// Ends `process` and its whole group, and returns when it is gone; `waiter` finishes with its exit.
    static func end(
        _ process: Process,
        waiter   : Task<Int32, Never>
    ) async {
        let group = process.processIdentifier
        let escalation = Task.detached {
            for signal in [SIGINT, SIGTERM, SIGKILL] {
                guard process.isRunning else { return }

                kill(-group, signal)
                try await Task.sleep(for: .seconds(1.5))
            }
        }
        _ = await waiter.value
        escalation.cancel()
        // What the tool started can outlive it.
        kill(-group, SIGKILL)
    }

    private func receive(_ chunk: Data) {
        let ready = state.withLock { state -> [Data] in
            state.buffer.append(chunk)
            var lines: [Data] = []
            while let newline = state.buffer.firstIndex(of: 0x0A) {
                lines.append(state.buffer.subdata(in: state.buffer.startIndex..<newline))
                state.buffer.removeSubrange(state.buffer.startIndex...newline)
            }
            if chunk.isEmpty, !state.buffer.isEmpty {
                lines.append(state.buffer)
                state.buffer.removeAll()
            }
            return lines
        }
        for line in ready {
            yield.yield(line)
        }
        if chunk.isEmpty {
            yield.finish()
        }
    }
}
#endif
