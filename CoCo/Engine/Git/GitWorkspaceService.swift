import Darwin
import Foundation

/// Read-only `/usr/bin/git` workspace inspection service (`COCO-014`).
///
/// Safety guarantees:
/// - Invokes `/usr/bin/git` directly with structured arguments (no shell interpolation).
/// - Strips inherited repository-selector environment variables (`GIT_DIR`, `GIT_WORK_TREE`, etc.).
/// - Disables interactive prompts, pagers, optional locks, external diffs, textconv, fsmonitor, and hooks.
/// - Enforces strict timeouts (`5s` inspect/metadata, `15s` diff) and bounded output buffers
///   (`4 MiB` patch, `64 KiB` stderr) with cooperative task cancellation.
/// - Rejects option-like revisions and validates references with `--end-of-options`.
nonisolated final class GitWorkspaceService: GitWorkspaceServing, Sendable {

    static let defaultExecutableURL = URL(fileURLWithPath: "/usr/bin/git")
    static let inspectTimeout: TimeInterval = 5
    static let diffTimeout: TimeInterval = 15
    static let maxPatchBytes: Int = 4 * 1024 * 1024
    static let maxMetadataBytes: Int = 4 * 1024 * 1024
    static let maxStderrBytes: Int = 64 * 1024

    private static let strippedEnvironmentKeys: Set<String> = [
        "GIT_DIR",
        "GIT_WORK_TREE",
        "GIT_INDEX_FILE",
        "GIT_OBJECT_DIRECTORY",
        "GIT_COMMON_DIR",
        "GIT_ALTERNATE_OBJECT_DIRECTORIES",
        "GIT_PREFIX",
        "GIT_CEILING_DIRECTORIES",
        "GIT_DISCOVERY_ACROSS_FILESYSTEM",
    ]

    private static let baseArguments: [String] = [
        "--no-pager",
        "--no-optional-locks",
        "-c", "core.fsmonitor=false",
        "-c", "core.hooksPath=/dev/null",
        "-c", "core.pager=cat",
        "-c", "core.quotepath=false",
        "-c", "core.editor=false",
        "-c", "diff.external=",
        "-c", "diff.noprefix=false",
        "-c", "diff.mnemonicPrefix=false",
        "-c", "color.ui=false",
        "-c", "color.diff=false",
        "-c", "credential.helper=",
        "-c", "gc.auto=0",
    ]

    private let executableURL: URL
    private let inspectTimeout: TimeInterval
    private let diffTimeout: TimeInterval
    private let maxPatchBytes: Int

    init(
        executableURL: URL = GitWorkspaceService.defaultExecutableURL,
        inspectTimeout: TimeInterval = GitWorkspaceService.inspectTimeout,
        diffTimeout: TimeInterval = GitWorkspaceService.diffTimeout,
        maxPatchBytes: Int = GitWorkspaceService.maxPatchBytes
    ) {
        self.executableURL = executableURL
        self.inspectTimeout = inspectTimeout
        self.diffTimeout = diffTimeout
        self.maxPatchBytes = maxPatchBytes
    }

    // MARK: - GitWorkspaceServing

    func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
        try validateDirectory(directoryURL)

        let topLevelOutput = try await runGit(
            arguments: ["rev-parse", "--path-format=absolute", "--show-toplevel"],
            in: directoryURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard topLevelOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: topLevelOutput.exitCode, stderr: topLevelOutput.stderrText)
        }

        let commonDirOutput = try await runGit(
            arguments: ["rev-parse", "--path-format=absolute", "--git-common-dir"],
            in: directoryURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard commonDirOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: commonDirOutput.exitCode, stderr: commonDirOutput.stderrText)
        }

        let rootPath = Self.stripTrailingNewline(String(decoding: topLevelOutput.stdout, as: UTF8.self))
        let commonDirPath = Self.stripTrailingNewline(String(decoding: commonDirOutput.stdout, as: UTF8.self))
        guard !rootPath.isEmpty, !commonDirPath.isEmpty else {
            throw .notRepository
        }

        let rootURL = URL(fileURLWithPath: rootPath).standardizedFileURL
        let commonDirURL = URL(fileURLWithPath: commonDirPath).standardizedFileURL

        let statusOutput = try await runGit(
            arguments: ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=no"],
            in: rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard statusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: statusOutput.exitCode, stderr: statusOutput.stderrText)
        }

        let snapshot = GitOutputParser.parseStatus(data: statusOutput.stdout)
        return GitWorkspace(
            rootURL: rootURL,
            commonDirURL: commonDirURL,
            branchName: snapshot.branchName,
            headCommit: snapshot.headCommit,
            isDetached: snapshot.isDetached,
            isUnborn: snapshot.isUnborn
        )
    }

    func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
        try validateDirectory(workspace.rootURL)

        switch comparison {
        case .workingTree:
            return try await loadWorkingTreeChanges(in: workspace, comparison: comparison)
        case .staged:
            return try await loadStagedChanges(in: workspace, comparison: comparison)
        case .branch(let base):
            let validatedBase = try Self.validateRevision(base)
            return try await loadBranchChanges(in: workspace, base: validatedBase, comparison: comparison)
        }
    }

    func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] {
        try validateDirectory(workspace.rootURL)

        let output = try await runGit(
            arguments: ["worktree", "list", "--porcelain", "-z"],
            in: workspace.rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard output.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: output.exitCode, stderr: output.stderrText)
        }
        return GitOutputParser.parseWorktrees(data: output.stdout)
    }

    // MARK: - Comparison loaders

    private func loadWorkingTreeChanges(
        in workspace: GitWorkspace,
        comparison: GitComparison
    ) async throws(GitError) -> GitChangeSet {
        let statusOutput = try await runGit(
            arguments: ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=all"],
            in: workspace.rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard statusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: statusOutput.exitCode, stderr: statusOutput.stderrText)
        }
        let statusSnapshot = GitOutputParser.parseStatus(data: statusOutput.stdout)

        let nameStatusOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--name-status", "-z", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard nameStatusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: nameStatusOutput.exitCode, stderr: nameStatusOutput.stderrText)
        }

        let numstatOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--numstat", "-z", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard numstatOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: numstatOutput.exitCode, stderr: numstatOutput.stderrText)
        }

        let patchOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: maxPatchBytes,
            truncateOnLimit: true
        )
        if !patchOutput.wasTruncated && patchOutput.exitCode != 0 {
            throw Self.classifyFailure(exitCode: patchOutput.exitCode, stderr: patchOutput.stderrText)
        }

        let nameStatuses = GitOutputParser.parseNameStatus(data: nameStatusOutput.stdout)
        let numstats = GitOutputParser.parseNumstat(data: numstatOutput.stdout)
        let changes = Self.mergeChanges(
            nameStatuses: nameStatuses,
            numstats: numstats,
            statusEntries: statusSnapshot.entries,
            includeUntracked: true
        )
        let hasConflicts = statusSnapshot.entries.contains { $0.isConflicted }
        let (patchText, isTruncated) = GitOutputParser.decodePatchUTF8(
            data: patchOutput.stdout,
            maxBytes: maxPatchBytes,
            forceTruncated: patchOutput.wasTruncated
        )

        return GitChangeSet(
            comparison: comparison,
            changes: changes,
            patch: patchText,
            isTruncated: isTruncated,
            hasConflicts: hasConflicts
        )
    }

    private func loadStagedChanges(
        in workspace: GitWorkspace,
        comparison: GitComparison
    ) async throws(GitError) -> GitChangeSet {
        let statusOutput = try await runGit(
            arguments: ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=no"],
            in: workspace.rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard statusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: statusOutput.exitCode, stderr: statusOutput.stderrText)
        }
        let statusSnapshot = GitOutputParser.parseStatus(data: statusOutput.stdout)

        let nameStatusOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--cached", "--name-status", "-z", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard nameStatusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: nameStatusOutput.exitCode, stderr: nameStatusOutput.stderrText)
        }

        let numstatOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--cached", "--numstat", "-z", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard numstatOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: numstatOutput.exitCode, stderr: numstatOutput.stderrText)
        }

        let patchOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--cached", "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: maxPatchBytes,
            truncateOnLimit: true
        )
        if !patchOutput.wasTruncated && patchOutput.exitCode != 0 {
            throw Self.classifyFailure(exitCode: patchOutput.exitCode, stderr: patchOutput.stderrText)
        }

        let nameStatuses = GitOutputParser.parseNameStatus(data: nameStatusOutput.stdout)
        let numstats = GitOutputParser.parseNumstat(data: numstatOutput.stdout)
        let changes = Self.mergeChanges(
            nameStatuses: nameStatuses,
            numstats: numstats,
            statusEntries: statusSnapshot.entries,
            includeUntracked: false
        )
        let hasConflicts = statusSnapshot.entries.contains { $0.isConflicted }
        let (patchText, isTruncated) = GitOutputParser.decodePatchUTF8(
            data: patchOutput.stdout,
            maxBytes: maxPatchBytes,
            forceTruncated: patchOutput.wasTruncated
        )

        return GitChangeSet(
            comparison: comparison,
            changes: changes,
            patch: patchText,
            isTruncated: isTruncated,
            hasConflicts: hasConflicts
        )
    }

    private func loadBranchChanges(
        in workspace: GitWorkspace,
        base: String,
        comparison: GitComparison
    ) async throws(GitError) -> GitChangeSet {
        let resolveOutput = try await runGit(
            arguments: ["rev-parse", "--verify", "--end-of-options", "\(base)^{commit}"],
            in: workspace.rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard resolveOutput.exitCode == 0 else {
            let detail = resolveOutput.stderrText.isEmpty
                ? "Could not resolve base revision '\(base)'."
                : resolveOutput.stderrText
            throw .commandFailed(exitCode: resolveOutput.exitCode, detail: detail)
        }
        let resolvedCommit = Self.stripTrailingNewline(String(decoding: resolveOutput.stdout, as: UTF8.self))
        guard !resolvedCommit.isEmpty else {
            throw .invalidInput("Could not resolve base revision '\(base)'.")
        }

        let statusOutput = try await runGit(
            arguments: ["status", "--porcelain=v2", "-z", "--branch", "--untracked-files=no"],
            in: workspace.rootURL,
            timeout: inspectTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard statusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: statusOutput.exitCode, stderr: statusOutput.stderrText)
        }
        let statusSnapshot = GitOutputParser.parseStatus(data: statusOutput.stdout)

        let nameStatusOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--name-status", "-z", "--end-of-options", resolvedCommit, "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard nameStatusOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: nameStatusOutput.exitCode, stderr: nameStatusOutput.stderrText)
        }

        let numstatOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--numstat", "-z", "--end-of-options", resolvedCommit, "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: Self.maxMetadataBytes,
            truncateOnLimit: false
        )
        guard numstatOutput.exitCode == 0 else {
            throw Self.classifyFailure(exitCode: numstatOutput.exitCode, stderr: numstatOutput.stderrText)
        }

        let patchOutput = try await runGit(
            arguments: ["diff", "--no-ext-diff", "--no-textconv", "-M", "--end-of-options", resolvedCommit, "--"],
            in: workspace.rootURL,
            timeout: diffTimeout,
            maxStdoutBytes: maxPatchBytes,
            truncateOnLimit: true
        )
        if !patchOutput.wasTruncated && patchOutput.exitCode != 0 {
            throw Self.classifyFailure(exitCode: patchOutput.exitCode, stderr: patchOutput.stderrText)
        }

        let nameStatuses = GitOutputParser.parseNameStatus(data: nameStatusOutput.stdout)
        let numstats = GitOutputParser.parseNumstat(data: numstatOutput.stdout)
        let changes = Self.mergeChanges(
            nameStatuses: nameStatuses,
            numstats: numstats,
            statusEntries: statusSnapshot.entries,
            includeUntracked: false
        )
        let hasConflicts = statusSnapshot.entries.contains { $0.isConflicted }
        let (patchText, isTruncated) = GitOutputParser.decodePatchUTF8(
            data: patchOutput.stdout,
            maxBytes: maxPatchBytes,
            forceTruncated: patchOutput.wasTruncated
        )

        return GitChangeSet(
            comparison: comparison,
            changes: changes,
            patch: patchText,
            isTruncated: isTruncated,
            hasConflicts: hasConflicts
        )
    }

    // MARK: - Merging & Validation

    private static func mergeChanges(
        nameStatuses: [GitOutputParser.NameStatusEntry],
        numstats: [GitOutputParser.NumstatEntry],
        statusEntries: [GitOutputParser.StatusEntry],
        includeUntracked: Bool
    ) -> [GitFileChange] {
        var numstatByKey: [String: GitOutputParser.NumstatEntry] = [:]
        for stat in numstats {
            let key = changeKey(path: stat.path, oldPath: stat.oldPath)
            numstatByKey[key] = stat
        }

        var conflictedPaths = Set<String>()
        for entry in statusEntries where entry.isConflicted {
            conflictedPaths.insert(entry.path)
        }

        var seenKeys = Set<String>()
        var result: [GitFileChange] = []

        for entry in nameStatuses {
            let key = changeKey(path: entry.path, oldPath: entry.oldPath)
            seenKeys.insert(key)
            let stat = numstatByKey[key] ?? numstatByKey[entry.path]
            let status: GitFileChange.Status = conflictedPaths.contains(entry.path) ? .conflicted : entry.status
            result.append(
                GitFileChange(
                    path: entry.path,
                    oldPath: entry.oldPath ?? stat?.oldPath,
                    status: status,
                    additions: stat?.additions,
                    deletions: stat?.deletions,
                    isBinary: stat?.isBinary ?? false
                )
            )
        }

        for entry in statusEntries where entry.isConflicted {
            let key = changeKey(path: entry.path, oldPath: nil)
            if !seenKeys.contains(key) && !result.contains(where: { $0.path == entry.path && $0.status == .conflicted }) {
                seenKeys.insert(key)
                result.append(
                    GitFileChange(
                        path: entry.path,
                        oldPath: nil,
                        status: .conflicted,
                        additions: nil,
                        deletions: nil,
                        isBinary: false
                    )
                )
            }
        }

        if includeUntracked {
            for entry in statusEntries where entry.isUntracked {
                let key = changeKey(path: entry.path, oldPath: nil)
                if !seenKeys.contains(key) {
                    seenKeys.insert(key)
                    result.append(
                        GitFileChange(
                            path: entry.path,
                            oldPath: nil,
                            status: .untracked,
                            additions: nil,
                            deletions: nil,
                            isBinary: false
                        )
                    )
                }
            }
        }

        return result
    }

    private static func changeKey(path: String, oldPath: String?) -> String {
        if let oldPath {
            return "\(oldPath)\u{0}\(path)"
        }
        return path
    }

    static func validateRevision(_ raw: String) throws(GitError) -> String {
        guard !raw.isEmpty else {
            throw .invalidInput("Base revision cannot be empty.")
        }
        guard !raw.hasPrefix("-") else {
            throw .invalidInput("Base revision cannot start with '-'.")
        }
        guard !raw.contains("..") else {
            throw .invalidInput("Base revision cannot contain range syntax '..'.")
        }
        for scalar in raw.unicodeScalars {
            if scalar.value <= 0x1F || scalar.value == 0x7F || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                throw .invalidInput("Base revision contains invalid whitespace or control characters.")
            }
        }
        return raw
    }

    func validateDirectory(_ directoryURL: URL) throws(GitError) {
        var isDirectory: ObjCBool = false
        let path = directoryURL.path(percentEncoded: false)
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw .invalidInput("Directory does not exist: \(path)")
        }
    }

    static func classifyFailure(exitCode: Int32, stderr: String) -> GitError {
        let lowercased = stderr.lowercased()
        if exitCode == 128 && lowercased.contains("not a git repository") {
            return .notRepository
        }
        return .commandFailed(exitCode: exitCode, detail: stderr)
    }

    private static func sanitizedEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        for key in strippedEnvironmentKeys {
            env.removeValue(forKey: key)
        }
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_PAGER"] = "cat"
        env["PAGER"] = "cat"
        env["GIT_OPTIONAL_LOCKS"] = "0"
        // Reading a partial clone never goes to its remote.
        env["GIT_NO_LAZY_FETCH"] = "1"
        env["GIT_ASKPASS"] = ""
        env["GIT_EDITOR"] = "false"
        env["LC_ALL"] = "C"
        return env
    }

    private static func stripTrailingNewline(_ string: String) -> String {
        if string.hasSuffix("\r\n") {
            return String(string.dropLast(2))
        }
        if string.hasSuffix("\n") {
            return String(string.dropLast())
        }
        return string
    }

    // MARK: - Subprocess Execution

    nonisolated struct ProcessOutput: Sendable {
        let exitCode: Int32
        let stdout: Data
        let stderr: Data
        let wasTruncated: Bool

        var stderrText: String {
            String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private nonisolated final class RunCoordinator: @unchecked Sendable {
        private let lock = NSLock()
        private let controlQueue = DispatchQueue(label: "com.coco.git.control", qos: .userInitiated)
        private var continuation: CheckedContinuation<ProcessOutput, any Error>?
        private var process: Process?
        private var timer: DispatchSourceTimer?
        private var isCancelled = false
        private var didLaunch = false
        private var didTimeout = false
        private var didTruncateStdout = false
        private var didExceedStdoutLimit = false
        private var hasResumed = false
        private var killScheduled = false

        init(continuation: CheckedContinuation<ProcessOutput, any Error>) {
            self.continuation = continuation
        }

        func attachProcess(_ process: Process, timeout: TimeInterval) -> Bool {
            lock.lock()
            if isCancelled {
                lock.unlock()
                return false
            }
            self.process = process
            let timer = DispatchSource.makeTimerSource(queue: controlQueue)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler { [weak self] in
                self?.markTimedOut()
            }
            self.timer = timer
            lock.unlock()
            timer.resume()
            return true
        }

        func markLaunched() {
            lock.lock()
            didLaunch = true
            let shouldTerminate = isCancelled || didTimeout || didTruncateStdout || didExceedStdoutLimit
            let runningProcess = process
            let shouldKill = shouldTerminate && !killScheduled && runningProcess != nil
            if shouldKill {
                killScheduled = true
            }
            lock.unlock()

            if shouldTerminate, let runningProcess {
                terminateProcess(runningProcess, scheduleForceKill: shouldKill)
            }
        }

        func cancel() {
            lock.lock()
            isCancelled = true
            let runningProcess = didLaunch ? process : nil
            let shouldKill = !killScheduled && runningProcess != nil
            if shouldKill {
                killScheduled = true
            }
            lock.unlock()

            if let runningProcess {
                terminateProcess(runningProcess, scheduleForceKill: shouldKill)
            }
        }

        func markTimedOut() {
            lock.lock()
            guard !hasResumed, !isCancelled, !didTruncateStdout, !didExceedStdoutLimit else {
                lock.unlock()
                return
            }
            didTimeout = true
            let runningProcess = didLaunch ? process : nil
            let shouldKill = !killScheduled && runningProcess != nil
            if shouldKill {
                killScheduled = true
            }
            lock.unlock()

            if let runningProcess {
                terminateProcess(runningProcess, scheduleForceKill: shouldKill)
            }
        }

        func markStdoutTruncated() {
            lock.lock()
            didTruncateStdout = true
            let runningProcess = process
            let shouldKill = !killScheduled && runningProcess != nil
            if shouldKill {
                killScheduled = true
            }
            lock.unlock()

            if let runningProcess {
                terminateProcess(runningProcess, scheduleForceKill: shouldKill)
            }
        }

        func markStdoutLimitExceeded() {
            lock.lock()
            didExceedStdoutLimit = true
            let runningProcess = process
            let shouldKill = !killScheduled && runningProcess != nil
            if shouldKill {
                killScheduled = true
            }
            lock.unlock()

            if let runningProcess {
                terminateProcess(runningProcess, scheduleForceKill: shouldKill)
            }
        }

        func finishCancelledBeforeLaunch() {
            resumeOnce(result: .failure(GitError.cancelled))
        }

        func finishLaunchError(_ error: any Error) {
            resumeOnce(result: .failure(GitError.commandFailed(exitCode: -1, detail: error.localizedDescription)))
        }

        func finish(exitCode: Int32, stdout: Data, stderr: Data) {
            lock.lock()
            let cancelled = isCancelled
            let timedOut = didTimeout
            let exceeded = didExceedStdoutLimit
            let truncated = didTruncateStdout
            lock.unlock()

            if cancelled {
                resumeOnce(result: .failure(GitError.cancelled))
            } else if timedOut {
                resumeOnce(result: .failure(GitError.timedOut))
            } else if exceeded {
                resumeOnce(result: .failure(GitError.outputLimitExceeded))
            } else {
                resumeOnce(
                    result: .success(
                        ProcessOutput(
                            exitCode: exitCode,
                            stdout: stdout,
                            stderr: stderr,
                            wasTruncated: truncated
                        )
                    )
                )
            }
        }

        private func terminateProcess(_ process: Process, scheduleForceKill: Bool) {
            let pid = process.processIdentifier
            guard pid > 0, process.isRunning else { return }
            kill(pid, SIGTERM)
            guard scheduleForceKill else { return }
            controlQueue.asyncAfter(deadline: .now() + 0.5) {
                if process.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }

        private func resumeOnce(result: Result<ProcessOutput, any Error>) {
            lock.lock()
            guard !hasResumed else {
                lock.unlock()
                return
            }
            hasResumed = true
            let activeTimer = timer
            timer = nil
            process = nil
            let pendingContinuation = continuation
            continuation = nil
            lock.unlock()

            activeTimer?.cancel()
            pendingContinuation?.resume(with: result)
        }
    }

    func runGit(
        arguments: [String],
        in workingDirectory: URL,
        timeout: TimeInterval,
        maxStdoutBytes: Int,
        truncateOnLimit: Bool
    ) async throws(GitError) -> ProcessOutput {
        if Task.isCancelled {
            throw .cancelled
        }

        let coordinatorHolder = CoordinatorHolder()
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ProcessOutput, any Error>) in
                    let coordinator = RunCoordinator(continuation: continuation)
                    coordinatorHolder.set(coordinator)

                    if Task.isCancelled {
                        coordinator.finishCancelledBeforeLaunch()
                        return
                    }

                    let executableURL = self.executableURL
                    let fullArguments = Self.baseArguments + arguments
                    let env = Self.sanitizedEnvironment()

                    DispatchQueue.global(qos: .userInitiated).async {
                        Self.executeProcess(
                            executableURL: executableURL,
                            arguments: fullArguments,
                            workingDirectory: workingDirectory,
                            environment: env,
                            timeout: timeout,
                            maxStdoutBytes: maxStdoutBytes,
                            maxStderrBytes: Self.maxStderrBytes,
                            truncateOnLimit: truncateOnLimit,
                            coordinator: coordinator
                        )
                    }
                }
            } onCancel: {
                coordinatorHolder.cancel()
            }
        } catch let gitError as GitError {
            throw gitError
        } catch {
            throw .commandFailed(exitCode: -1, detail: error.localizedDescription)
        }
    }

    private nonisolated final class CoordinatorHolder: @unchecked Sendable {
        private let lock = NSLock()
        private var coordinator: RunCoordinator?
        private var cancelledBeforeSet = false

        func set(_ coordinator: RunCoordinator) {
            lock.lock()
            self.coordinator = coordinator
            let shouldCancel = cancelledBeforeSet
            lock.unlock()
            if shouldCancel {
                coordinator.cancel()
            }
        }

        func cancel() {
            lock.lock()
            let existing = coordinator
            if existing == nil {
                cancelledBeforeSet = true
            }
            lock.unlock()
            existing?.cancel()
        }
    }

    private static func executeProcess(
        executableURL: URL,
        arguments: [String],
        workingDirectory: URL,
        environment: [String: String],
        timeout: TimeInterval,
        maxStdoutBytes: Int,
        maxStderrBytes: Int,
        truncateOnLimit: Bool,
        coordinator: RunCoordinator
    ) {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        guard coordinator.attachProcess(process, timeout: timeout) else {
            try? stdoutPipe.fileHandleForReading.close()
            try? stdoutPipe.fileHandleForWriting.close()
            try? stderrPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForWriting.close()
            coordinator.finishCancelledBeforeLaunch()
            return
        }

        do {
            try process.run()
            coordinator.markLaunched()
        } catch {
            try? stdoutPipe.fileHandleForReading.close()
            try? stdoutPipe.fileHandleForWriting.close()
            try? stderrPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForWriting.close()
            coordinator.finishLaunchError(error)
            return
        }

        // Close write ends in the parent so readers receive EOF when the child exits.
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()

        let stdoutBox = DataBox()
        let stderrBox = DataBox()
        let readGroup = DispatchGroup()

        let stdoutFD = stdoutPipe.fileHandleForReading.fileDescriptor
        let stderrFD = stderrPipe.fileHandleForReading.fileDescriptor

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = drainDescriptor(
                stdoutFD,
                maxBytes: maxStdoutBytes,
                onLimitReached: {
                    if truncateOnLimit {
                        coordinator.markStdoutTruncated()
                    } else {
                        coordinator.markStdoutLimitExceeded()
                    }
                }
            )
            stdoutBox.set(result)
            readGroup.leave()
        }

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = drainDescriptor(
                stderrFD,
                maxBytes: maxStderrBytes,
                onLimitReached: nil
            )
            stderrBox.set(result)
            readGroup.leave()
        }

        process.waitUntilExit()
        readGroup.wait()

        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()

        coordinator.finish(
            exitCode: process.terminationStatus,
            stdout: stdoutBox.get(),
            stderr: stderrBox.get()
        )
    }

    private static func drainDescriptor(
        _ fd: Int32,
        maxBytes: Int,
        onLimitReached: (() -> Void)?
    ) -> Data {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var collected = Data()
        var triggeredLimit = false

        while true {
            let bytesRead = Darwin.read(fd, &buffer, buffer.count)
            if bytesRead > 0 {
                if !triggeredLimit {
                    let remaining = maxBytes - collected.count
                    if bytesRead <= remaining {
                        collected.append(contentsOf: buffer[0..<bytesRead])
                    } else {
                        if remaining > 0 {
                            collected.append(contentsOf: buffer[0..<remaining])
                        }
                        triggeredLimit = true
                        onLimitReached?()
                    }
                }
            } else if bytesRead == 0 {
                break
            } else if errno == EINTR {
                continue
            } else {
                break
            }
        }
        return collected
    }

    private nonisolated final class DataBox: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()

        func set(_ newData: Data) {
            lock.lock()
            data = newData
            lock.unlock()
        }

        func get() -> Data {
            lock.lock()
            let snapshot = data
            lock.unlock()
            return snapshot
        }
    }
}
