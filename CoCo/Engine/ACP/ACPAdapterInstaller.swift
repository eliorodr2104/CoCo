#if os(macOS)
import Foundation

/// Installs a verified `@agentclientprotocol` adapter via `npm` only after explicit user action
/// and confirmation. Never uses shell interpolation.
nonisolated enum ACPAdapterInstaller {

    enum InstallError: LocalizedError, Sendable, Equatable {
        case npmNotFound
        case failed(exitCode: Int32, detail: String)
        case timedOut
        case binaryMissingAfterInstall(executable: String)

        var errorDescription: String? {
            switch self {
            case .npmNotFound:
                "npm was not found on this Mac. Install Node.js (e.g. brew install node) and try again."
            case .failed(let exitCode, let detail):
                detail.isEmpty
                    ? "npm install failed with exit code \(exitCode)."
                    : "npm install failed (\(exitCode)): \(detail)"
            case .timedOut:
                "Installation timed out after 120 seconds."
            case .binaryMissingAfterInstall(let executable):
                "npm finished, but \(executable) was not found on PATH. Check your npm global bin directory."
            }
        }
    }

    static func resolvedAdapterPath(for recommendation: ACPAdapterRecommendation) -> String? {
        StdioACPTransport.resolveExecutable(recommendation.executableName)
    }

    static func install(
        _ recommendation: ACPAdapterRecommendation,
        timeout         : Duration = .seconds(120)
    ) async throws(InstallError) -> String {
        guard let npmPath = StdioACPTransport.resolveExecutable("npm") else {
            throw .npmNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: npmPath)
        process.arguments     = recommendation.installArguments
        process.environment   = StdioACPTransport.mergedEnvironment(with: [:])

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError  = outputPipe
        process.standardInput  = FileHandle.nullDevice

        let exitStatus: Int32
        let tailOutput: String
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
            let full = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            tailOutput = full.count > 400 ? String(full.suffix(400)) : full
        } catch let error as InstallError {
            throw error
        } catch {
            throw .failed(exitCode: -1, detail: error.localizedDescription)
        }

        guard exitStatus == 0 else {
            throw .failed(exitCode: exitStatus, detail: tailOutput)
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
            if ContinuousClock.now >= deadline {
                return false
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return true
    }
}
#endif
