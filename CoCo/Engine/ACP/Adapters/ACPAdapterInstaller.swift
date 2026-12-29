#if os(macOS)
import Foundation

/// Installs a verified `@agentclientprotocol` adapter via `npm` only after explicit user action
/// and confirmation. Never uses shell interpolation.
nonisolated enum ACPAdapterInstaller {

    /// How whoever offers an adapter has it installed.
    typealias Install = @Sendable (ACPAdapterRecommendation, ACPAdapterVersion?) async throws(InstallError) -> String

    enum InstallError: LocalizedError, Sendable, Equatable {
        case npmNotFound
        case failed(exitCode: Int32, detail: String)
        case timedOut
        case binaryMissingAfterInstall(executable: String)

        var errorDescription: String? {
            switch self {
            case .npmNotFound:
                "npm was not found. It comes with Node.js."
            case .failed(let exitCode, let detail):
                detail.isEmpty ? "npm stopped with exit code \(exitCode)." : detail
            case .timedOut:
                "npm took too long and was stopped."
            case .binaryMissingAfterInstall(let executable):
                "npm finished, but \(executable) is not on your PATH."
            }
        }

        /// A command the person can run to put it right, when there is one.
        var fixCommand: String? {
            self == .npmNotFound ? "brew install node" : nil
        }
    }

    static func resolvedAdapterPath(for recommendation: ACPAdapterRecommendation) -> String? {
        StdioACPTransport.resolveExecutable(recommendation.executableName)
    }

    /// Where the adapters that are installed are.
    @concurrent
    static func resolvedAdapterPaths() async -> [ModelProvider: String] {
        ACPAdapterRecommendation.all.compactMapValues(resolvedAdapterPath)
    }

    /// Runs npm off the main actor. Without a `version` it installs the newest one.
    @concurrent
    static func install(
        _ recommendation: ACPAdapterRecommendation,
        version         : ACPAdapterVersion? = nil,
        timeout         : Duration = .seconds(120)
    ) async throws(InstallError) -> String {
        guard let npmPath = StdioACPTransport.resolveExecutable("npm") else {
            throw .npmNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: npmPath)
        process.arguments     = recommendation.installArguments(of: version)
        process.environment   = StdioACPTransport.mergedEnvironment(with: [:])

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError  = outputPipe
        process.standardInput  = FileHandle.nullDevice

        let exitStatus: Int32
        let output: String
        do {
            try process.run()
            let readerTask = Task.detached(priority: .utility) {
                (try? outputPipe.fileHandleForReading.readToEnd()) ?? Data()
            }
            let finished = await waitForExit(process, timeout: timeout)
            if !finished {
                process.terminate()
                readerTask.cancel()
                throw InstallError.timedOut
            }
            exitStatus = process.terminationStatus
            let data = await readerTask.value
            output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        } catch let error as InstallError {
            throw error
        } catch {
            throw .failed(exitCode: -1, detail: error.localizedDescription)
        }

        guard exitStatus == 0 else {
            throw .failed(exitCode: exitStatus, detail: output)
        }

        guard let installedPath = resolvedAdapterPath(for: recommendation) else {
            throw .binaryMissingAfterInstall(executable: recommendation.executableName)
        }
        return installedPath
    }

    private static func waitForExit(
        _ process: Process,
        timeout  : Duration
    ) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while process.isRunning {
            // Called off, it would no longer wait between one look and the next.
            if ContinuousClock.now >= deadline || Task.isCancelled {
                return false
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return true
    }
}
#endif
