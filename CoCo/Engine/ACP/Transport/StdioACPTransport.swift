#if os(macOS)
import Foundation

/// Spawns a local ACP agent CLI and exchanges newline-delimited JSON-RPC messages over stdio.
actor StdioACPTransport: ACPTransport {

    /// Everything the process does, in the order it does it.
    private enum Event: Sendable {
        /// Empty at the end of the output.
        case output(Data)
        case errors(Data)
        case exited(Int32)
        /// The output is still open long after the exit: something the process left running holds it.
        case abandoned
    }

    private static let maximumDiagnosticsBytes = 8 * 1024

    let incomingLines: AsyncStream<Data>

    private let executable : String
    private let arguments  : [String]
    private let environment: [String: String]
    private let directory  : String?
    private let writeLimit : Duration
    private let lineYield  : AsyncStream<Data>.Continuation
    /// A write waits for the agent to read, which must not keep the actor from stopping it.
    private let writer     = DispatchQueue(label: "CoCo.StdioACPTransport.writer")

    private var process       : Process?
    private var waiter        : Task<Int32, Never>?
    private var events        : AsyncStream<Event>.Continuation?
    private var writes        : [UUID: CheckedContinuation<ProviderError?, Never>] = [:]
    private var exitStatus    : Int32?
    private var hasAllOutput  = false
    private var stdinHandle   : FileHandle?
    private var stdoutHandle  : FileHandle?
    private var stderrHandle  : FileHandle?
    private var stdoutBuffer  = Data()
    private var stderrData    = Data()
    private var isRunning     = false

    init(
        executable : String,
        arguments  : [String] = [],
        environment: [String: String] = [:],
        directory  : String? = nil,
        writeLimit : Duration = .seconds(10)
    ) {
        self.executable  = executable
        self.arguments   = arguments
        self.environment = environment
        self.directory   = directory
        self.writeLimit  = writeLimit

        var capturedContinuation: AsyncStream<Data>.Continuation?
        self.incomingLines = AsyncStream<Data> { continuation in
            capturedContinuation = continuation
        }
        guard let continuation = capturedContinuation else {
            preconditionFailure("AsyncStream builder must run synchronously")
        }
        self.lineYield = continuation
    }

    init(profile: ProviderProfile) {
        self.init(
            executable : profile.executable,
            arguments  : profile.arguments,
            environment: profile.environment
        )
    }

    func start() async throws(ProviderError) {
        guard !isRunning else { return }

        guard let resolvedPath = Self.resolveExecutable(executable) else {
            throw .executableNotFound(executable)
        }

        let proc   = Process()
        let stdin  = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()

        proc.executableURL  = URL(fileURLWithPath: resolvedPath)
        proc.arguments      = arguments
        proc.environment    = Self.mergedEnvironment(with: environment)
        proc.standardInput  = stdin
        if let directory { proc.currentDirectoryURL = URL(filePath: directory) }
        proc.standardOutput = stdout
        proc.standardError  = stderr

        let outReader = stdout.fileHandleForReading
        let errReader = stderr.fileHandleForReading

        let (stream, events) = AsyncStream<Event>.makeStream()
        let (exit, exited)   = AsyncStream<Int32>.makeStream()

        outReader.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            }
            events.yield(.output(chunk))
        }
        errReader.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            }
            events.yield(.errors(chunk))
        }
        proc.terminationHandler = { terminated in
            exited.yield(terminated.terminationStatus)
            exited.finish()
            events.yield(.exited(terminated.terminationStatus))
        }

        do {
            try proc.run()
        } catch {
            outReader.readabilityHandler = nil
            errReader.readabilityHandler = nil
            throw .transportFailed(error.localizedDescription)
        }
        // An agent that dies while it is written to must not end CoCo with it: the write fails instead.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        // The one reader of all of it: a task for each chunk could take them out of order.
        Task { [weak self] in
            for await event in stream {
                await self?.handle(event)
            }
        }
        waiter = Task.detached {
            for await status in exit { return status }
            return -1
        }
        self.events  = events
        exitStatus   = nil
        hasAllOutput = false
        process      = proc
        stdinHandle  = stdin.fileHandleForWriting
        stdoutHandle = outReader
        stderrHandle = errReader
        stdoutBuffer = Data()
        stderrData   = Data()
        isRunning    = true
    }

    func sendLine(_ data: Data) async throws(ProviderError) {
        guard isRunning, let stdinHandle else {
            throw .processNotRunning
        }
        let payload = data.last == 0x0A ? data : data + Data([0x0A])
        let id      = UUID()
        let limit   = Task { [writeLimit] in
            try await Task.sleep(for: writeLimit)
            endWrite(id, .transportFailed("The agent stopped reading what it is sent."))
        }
        defer { limit.cancel() }

        let failure = await withCheckedContinuation { continuation in
            writes[id] = continuation
            writer.async {
                var failure: ProviderError?
                do {
                    try stdinHandle.write(contentsOf: payload)
                } catch {
                    failure = .transportFailed(error.localizedDescription)
                }
                Task { [failure] in await self.endWrite(id, failure) }
            }
        }
        if let failure { throw failure }
    }

    private func endWrite(_ id: UUID, _ failure: ProviderError?) {
        writes.removeValue(forKey: id)?.resume(returning: failure)
    }

    /// Ends the agent and whatever it started, and returns when it is really gone.
    func stop() async {
        let running = process
        let waiter  = waiter
        finish()
        if let running, let waiter {
            await CLIProcess.end(running, waiter: waiter)
        }
    }

    func recentDiagnostics() async -> String {
        String(
            data    : stderrData,
            encoding: .utf8
        )?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func handle(_ event: Event) {
        // Told to stop, it has nothing more to say.
        guard events != nil else { return }

        switch event {
        case .output(let chunk):
            handleStdout(chunk)
        case .errors(let chunk):
            handleStderr(chunk)
        case .exited(let status):
            handleTermination(status: status)
        case .abandoned:
            flushRemainingStdout()
            finish()
        }
    }

    private func handleStdout(_ chunk: Data) {
        guard !chunk.isEmpty else {
            hasAllOutput = true
            flushRemainingStdout()
            if exitStatus != nil {
                finish()
            }
            return
        }
        stdoutBuffer.append(chunk)
        while let newlineIndex = stdoutBuffer.firstIndex(of: 0x0A) {
            var line = stdoutBuffer.subdata(in: stdoutBuffer.startIndex..<newlineIndex)
            stdoutBuffer.removeSubrange(stdoutBuffer.startIndex...newlineIndex)
            if line.last == 0x0D {
                line.removeLast()
            }
            if !line.isEmpty {
                lineYield.yield(line)
            }
        }
    }

    private func flushRemainingStdout() {
        guard !stdoutBuffer.isEmpty else { return }
        var line = stdoutBuffer
        stdoutBuffer.removeAll(keepingCapacity: false)
        if line.last == 0x0D {
            line.removeLast()
        }
        if !line.isEmpty {
            lineYield.yield(line)
        }
    }

    private func handleStderr(_ chunk: Data) {
        stderrData.append(chunk)
        if stderrData.count > Self.maximumDiagnosticsBytes {
            let overflow = stderrData.count - Self.maximumDiagnosticsBytes
            stderrData.removeFirst(overflow)
        }
    }

    /// The exit can be told before the last of the output, which is still in the pipe.
    private func handleTermination(status: Int32) {
        isRunning  = false
        exitStatus = status
        if status != 0, stderrData.isEmpty {
            stderrData.append(Data("Process exited with status \(status)".utf8))
        }
        guard !hasAllOutput else {
            finish()
            return
        }
        Task { [events] in
            try? await Task.sleep(for: .seconds(1))
            events?.yield(.abandoned)
        }
    }

    /// Lets go of the process and ends the lines and the writes still waiting.
    private func finish() {
        stdoutHandle?.readabilityHandler = nil
        stderrHandle?.readabilityHandler = nil
        if let stdinHandle {
            // After the write under way, if any: it holds the same descriptor.
            writer.async { try? stdinHandle.close() }
        }
        stdinHandle  = nil
        stdoutHandle = nil
        stderrHandle = nil
        process      = nil
        waiter       = nil
        isRunning    = false
        events?.finish()
        events       = nil
        for id in writes.keys {
            endWrite(id, .processNotRunning)
        }
        lineYield.finish()
    }

    /// Resolves `name` against absolute paths, inherited `PATH`, and common macOS CLI locations.
    static func resolveExecutable(_ name: String) -> String? {
        let fileManager = FileManager.default
        if name.contains("/") {
            let expanded = (name as NSString).expandingTildeInPath
            return fileManager.isExecutableFile(atPath: expanded) ? expanded : nil
        }

        let searchPaths = searchDirectories()
        for directory in searchPaths {
            let candidate = (directory as NSString).appendingPathComponent(name)
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    static func mergedEnvironment(with overrides: [String: String]) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let combined = searchDirectories()
        env["PATH"] = combined.joined(separator: ":")
        for (key, value) in overrides {
            env[key] = value
        }
        return env
    }

    private static func searchDirectories() -> [String] {
        let inherited = ProcessInfo.processInfo.environment["PATH"]?
            .split(separator: ":")
            .map(String.init) ?? []
        let home = NSHomeDirectory()
        let extras = [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "\(home)/.local/bin",
            "\(home)/.npm-global/bin",
            "\(home)/.nvm/current/bin",
            "/usr/bin",
            "/bin",
        ]
        var seen = Set<String>()
        var ordered: [String] = []
        for path in inherited + extras where !path.isEmpty {
            if seen.insert(path).inserted {
                ordered.append(path)
            }
        }
        return ordered
    }
}
#endif
