#if os(macOS)
import Foundation

/// Spawns a local ACP agent CLI and exchanges newline-delimited JSON-RPC messages over stdio.
actor StdioACPTransport: ACPTransport {

    private static let maximumDiagnosticsBytes = 8 * 1024

    let incomingLines: AsyncStream<Data>

    private let executable : String
    private let arguments  : [String]
    private let environment: [String: String]
    private let lineYield  : AsyncStream<Data>.Continuation

    private var process       : Process?
    private var stdinHandle   : FileHandle?
    private var stdoutHandle  : FileHandle?
    private var stderrHandle  : FileHandle?
    private var stdoutBuffer  = Data()
    private var stderrData    = Data()
    private var isRunning     = false

    init(
        executable : String,
        arguments  : [String] = [],
        environment: [String: String] = [:]
    ) {
        self.executable  = executable
        self.arguments   = arguments
        self.environment = environment

        var capturedContinuation: AsyncStream<Data>.Continuation?
        self.incomingLines = AsyncStream<Data> { continuation in
            capturedContinuation = continuation
        }
        guard let continuation = capturedContinuation else {
            preconditionFailure("AsyncStream builder must run synchronously")
        }
        self.lineYield = continuation
    }

    init(profile: ACPAgentProfile) {
        self.init(
            executable : profile.executable,
            arguments  : profile.arguments,
            environment: profile.environment
        )
    }

    func start() async throws(ACPError) {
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
        proc.standardOutput = stdout
        proc.standardError  = stderr

        let outReader = stdout.fileHandleForReading
        let errReader = stderr.fileHandleForReading

        outReader.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            Task {
                await self?.handleStdout(chunk)
            }
        }
        errReader.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            Task {
                await self?.handleStderr(chunk)
            }
        }
        proc.terminationHandler = { [weak self] terminated in
            Task {
                await self?.handleTermination(status: terminated.terminationStatus)
            }
        }

        do {
            try proc.run()
        } catch {
            outReader.readabilityHandler = nil
            errReader.readabilityHandler = nil
            throw .transportFailed(error.localizedDescription)
        }

        process      = proc
        stdinHandle  = stdin.fileHandleForWriting
        stdoutHandle = outReader
        stderrHandle = errReader
        stdoutBuffer = Data()
        stderrData   = Data()
        isRunning    = true
    }

    func sendLine(_ data: Data) async throws(ACPError) {
        guard isRunning, let stdinHandle else {
            throw .processNotRunning
        }
        var payload = data
        if payload.last != 0x0A {
            payload.append(0x0A)
        }
        do {
            try stdinHandle.write(contentsOf: payload)
        } catch {
            throw .transportFailed(error.localizedDescription)
        }
    }

    func stop() async {
        let activeProcess = process
        cleanupHandles()
        isRunning = false
        if let activeProcess, activeProcess.isRunning {
            activeProcess.terminate()
        }
        process = nil
        lineYield.finish()
    }

    func recentDiagnostics() async -> String {
        String(
            data    : stderrData,
            encoding: .utf8
        )?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func handleStdout(_ chunk: Data) {
        guard !chunk.isEmpty else {
            stdoutHandle?.readabilityHandler = nil
            flushRemainingStdout()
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
        guard !chunk.isEmpty else {
            stderrHandle?.readabilityHandler = nil
            return
        }
        stderrData.append(chunk)
        if stderrData.count > Self.maximumDiagnosticsBytes {
            let overflow = stderrData.count - Self.maximumDiagnosticsBytes
            stderrData.removeFirst(overflow)
        }
    }

    private func handleTermination(status: Int32) {
        flushRemainingStdout()
        cleanupHandles()
        isRunning = false
        process   = nil
        if status != 0, stderrData.isEmpty {
            stderrData.append(Data("Process exited with status \(status)".utf8))
        }
        lineYield.finish()
    }

    private func cleanupHandles() {
        stdoutHandle?.readabilityHandler = nil
        stderrHandle?.readabilityHandler = nil
        try? stdinHandle?.close()
        stdinHandle  = nil
        stdoutHandle = nil
        stderrHandle = nil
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
