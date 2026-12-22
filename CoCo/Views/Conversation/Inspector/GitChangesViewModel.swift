import Foundation
import Observation

/// Coordinates read-only Git inspection, comparison switching, and worktree loading
/// with stale-read cancellation (`COCO-014`).
@Observable
@MainActor
final class GitChangesViewModel {

    nonisolated struct PatchLine: Identifiable, Sendable, Equatable {
        nonisolated enum Kind: Sendable, Equatable {
            case context
            case addition
            case deletion
            case hunkHeader
            case fileHeader
        }

        let id: Int
        let text: String
        let kind: Kind
    }

    nonisolated static let maxRenderedPatchLines = 2_000

    private let service: any GitWorkspaceServing
    private var loadTask: Task<Void, Never>?
    private var loadGeneration: UInt64 = 0

    private(set) var directoryURL: URL?
    private(set) var workspace: GitWorkspace?
    private(set) var changeSet: GitChangeSet?
    private(set) var worktrees: [GitWorktree] = []
    private(set) var patchLines: [PatchLine] = []
    private(set) var isPatchLineCapped = false
    private(set) var isNotRepository = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var comparison: GitComparison = .workingTree
    var baseBranchInput = "main"
    var selectedChangeID: GitFileChange.ID?

    init(service: any GitWorkspaceServing) {
        self.service = service
    }

    var totalAdditions: Int {
        changeSet?.changes.reduce(0) { $0 + ($1.additions ?? 0) } ?? 0
    }

    var totalDeletions: Int {
        changeSet?.changes.reduce(0) { $0 + ($1.deletions ?? 0) } ?? 0
    }

    var headerBranchTitle: String {
        guard let workspace else { return "No checkout" }
        if workspace.isUnborn {
            return workspace.branchName.map { "\($0) (unborn)" } ?? "Unborn branch"
        }
        if workspace.isDetached {
            return "Detached HEAD"
        }
        return workspace.branchName ?? "HEAD"
    }

    var shortHeadCommit: String? {
        guard let commit = workspace?.headCommit, !commit.isEmpty else { return nil }
        return String(commit.prefix(7))
    }

    func load(directoryURL: URL?) {
        let normalizedURL = directoryURL?.standardizedFileURL
        guard let normalizedURL else {
            cancel()
            self.directoryURL = nil
            workspace = nil
            changeSet = nil
            worktrees = []
            patchLines = []
            isPatchLineCapped = false
            isNotRepository = false
            errorMessage = nil
            selectedChangeID = nil
            return
        }

        let directoryChanged = self.directoryURL != normalizedURL
        self.directoryURL = normalizedURL
        if directoryChanged {
            workspace = nil
            changeSet = nil
            worktrees = []
            patchLines = []
            isPatchLineCapped = false
            selectedChangeID = nil
            isNotRepository = false
            errorMessage = nil
        }

        startFullLoad(for: normalizedURL, comparison: comparison)
    }

    func selectComparison(_ newComparison: GitComparison) {
        comparison = newComparison
        guard let directoryURL else { return }

        if let workspace {
            startChangesOnlyLoad(in: workspace, comparison: newComparison)
        } else {
            startFullLoad(for: directoryURL, comparison: newComparison)
        }
    }

    func applyBaseBranch(_ rawBase: String) {
        let trimmed = rawBase.trimmingCharacters(in: .whitespacesAndNewlines)
        baseBranchInput = trimmed
        selectComparison(.branch(base: trimmed))
    }

    func refresh() {
        guard let directoryURL else { return }
        startFullLoad(for: directoryURL, comparison: comparison)
    }

    func cancel() {
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
    }

    // MARK: - Task orchestration

    private func startFullLoad(for url: URL, comparison: GitComparison) {
        loadGeneration &+= 1
        let generation = loadGeneration
        loadTask?.cancel()

        isLoading = true
        errorMessage = nil
        isNotRepository = false

        loadTask = Task { [weak self, service] in
            guard let self else { return }
            defer {
                if generation == self.loadGeneration {
                    self.isLoading = false
                }
            }

            do {
                let inspected = try await service.inspect(at: url)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                self.workspace = inspected
                self.isNotRepository = false

                let fetchedWorktrees = try await service.worktrees(in: inspected)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                self.worktrees = fetchedWorktrees

                let fetchedChanges = try await service.changes(in: inspected, comparison: comparison)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                let (lines, capped) = await Self.splitPatchOffMainActor(fetchedChanges.patch)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }

                self.changeSet = fetchedChanges
                self.patchLines = lines
                self.isPatchLineCapped = capped
                self.errorMessage = nil
                self.reconcileSelection(with: fetchedChanges)
            } catch let error as GitError {
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                switch error {
                case .cancelled:
                    return
                case .notRepository:
                    self.workspace = nil
                    self.changeSet = nil
                    self.worktrees = []
                    self.patchLines = []
                    self.isPatchLineCapped = false
                    self.isNotRepository = true
                    self.errorMessage = nil
                default:
                    self.changeSet = nil
                    self.patchLines = []
                    self.isPatchLineCapped = false
                    self.errorMessage = error.errorDescription ?? String(describing: error)
                }
            } catch {
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                self.changeSet = nil
                self.patchLines = []
                self.isPatchLineCapped = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func startChangesOnlyLoad(in workspace: GitWorkspace, comparison: GitComparison) {
        loadGeneration &+= 1
        let generation = loadGeneration
        loadTask?.cancel()

        isLoading = true
        errorMessage = nil

        loadTask = Task { [weak self, service] in
            guard let self else { return }
            defer {
                if generation == self.loadGeneration {
                    self.isLoading = false
                }
            }

            do {
                let fetchedChanges = try await service.changes(in: workspace, comparison: comparison)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                let (lines, capped) = await Self.splitPatchOffMainActor(fetchedChanges.patch)
                guard generation == self.loadGeneration, !Task.isCancelled else { return }

                self.changeSet = fetchedChanges
                self.patchLines = lines
                self.isPatchLineCapped = capped
                self.errorMessage = nil
                self.reconcileSelection(with: fetchedChanges)
            } catch let error as GitError {
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                if case .cancelled = error {
                    return
                }
                self.changeSet = nil
                self.patchLines = []
                self.isPatchLineCapped = false
                self.errorMessage = error.errorDescription ?? String(describing: error)
            } catch {
                guard generation == self.loadGeneration, !Task.isCancelled else { return }
                self.changeSet = nil
                self.patchLines = []
                self.isPatchLineCapped = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func reconcileSelection(with changeSet: GitChangeSet) {
        if let selectedChangeID, changeSet.changes.contains(where: { $0.id == selectedChangeID }) {
            return
        }
        selectedChangeID = changeSet.changes.first?.id
    }

    nonisolated static func splitPatchOffMainActor(
        _ patch: String,
        maxLines: Int = maxRenderedPatchLines
    ) async -> (lines: [PatchLine], isCapped: Bool) {
        await Task.detached(priority: .userInitiated) {
            parsePatchLines(patch, maxLines: maxLines)
        }.value
    }

    nonisolated static func parsePatchLines(_ patch: String, maxLines: Int = maxRenderedPatchLines) -> (lines: [PatchLine], isCapped: Bool) {
        guard !patch.isEmpty else { return ([], false) }

        var lines: [PatchLine] = []
        lines.reserveCapacity(min(256, maxLines))
        var lineIndex = 0
        var isCapped = false

        patch.enumerateLines { line, stop in
            if lineIndex >= maxLines {
                isCapped = true
                stop = true
                return
            }
            lines.append(
                PatchLine(
                    id: lineIndex,
                    text: line,
                    kind: classifyPatchLine(line)
                )
            )
            lineIndex += 1
        }
        return (lines, isCapped)
    }

    private nonisolated static func classifyPatchLine(_ line: String) -> PatchLine.Kind {
        if line.hasPrefix("diff --git ")
            || line.hasPrefix("index ")
            || line.hasPrefix("--- ")
            || line.hasPrefix("+++ ")
            || line.hasPrefix("rename from ")
            || line.hasPrefix("rename to ")
            || line.hasPrefix("similarity index ")
            || line.hasPrefix("new file mode ")
            || line.hasPrefix("deleted file mode ")
            || line.hasPrefix("Binary files ") {
            return .fileHeader
        }
        if line.hasPrefix("@@") {
            return .hunkHeader
        }
        if line.hasPrefix("+") {
            return .addition
        }
        if line.hasPrefix("-") {
            return .deletion
        }
        return .context
    }
}
