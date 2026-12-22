#if os(macOS)
import Foundation
import SwiftUI

/// Read-only native macOS inspector for Git branch state, comparisons, diffs, and worktrees (`COCO-014`).
struct GitChangesView: View {

    private enum ComparisonTab: String, CaseIterable, Identifiable {
        case workingTree
        case staged
        case branch

        var id: String { rawValue }

        var title: String {
            switch self {
            case .workingTree: "Working Tree"
            case .staged:      "Staged"
            case .branch:      "Branch"
            }
        }
    }

    private static let cardRadius = CoCoRadii.codeBox

    @Environment(\.cocoTheme) private var theme
    @Environment(\.editorTypography) private var typography
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: GitChangesViewModel
    @State private var isWorktreesExpanded = true

    private var accent: Color { Color(theme.accentColorName) }

    private var selectedTab: ComparisonTab {
        switch viewModel.comparison {
        case .workingTree: .workingTree
        case .staged:      .staged
        case .branch:      .branch
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar

            attributionNotice

            if !viewModel.isNotRepository && viewModel.workspace != nil {
                comparisonControls
            }

            contentArea

            if !viewModel.worktrees.isEmpty {
                worktreesSection
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(theme.groundColorName))
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: viewModel.isNotRepository ? "folder" : "arrow.triangle.branch")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(viewModel.isNotRepository ? Color.secondary : accent)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(viewModel.isNotRepository ? "Plain folder" : viewModel.headerBranchTitle)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let sha = viewModel.shortHeadCommit, !viewModel.isNotRepository {
                        Text(sha)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(theme.surfaceColorName), in: Capsule())
                    }
                }

                if let root = viewModel.workspace?.rootURL ?? viewModel.directoryURL {
                    Text(root.lastPathComponent)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 4)

            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                viewModel.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .foregroundStyle((viewModel.directoryURL == nil || viewModel.isLoading) ? .tertiary : .secondary)
            }
            .buttonStyle(.plain)
            .help("Refresh Git status")
            .disabled(viewModel.directoryURL == nil || viewModel.isLoading)
        }
    }

    private var attributionNotice: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Working-tree changes (not attributed to a specific turn)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Comparison Controls

    private var comparisonControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(
                "Comparison",
                selection: Binding(
                    get: { selectedTab },
                    set: { newTab in
                        switch newTab {
                        case .workingTree:
                            viewModel.selectComparison(.workingTree)
                        case .staged:
                            viewModel.selectComparison(.staged)
                        case .branch:
                            let base = viewModel.baseBranchInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            viewModel.selectComparison(.branch(base: base.isEmpty ? "main" : base))
                        }
                    }
                )
            ) {
                ForEach(ComparisonTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if case .branch = viewModel.comparison {
                HStack(spacing: 6) {
                    Text("Base")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("main", text: $viewModel.baseBranchInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .onSubmit {
                            viewModel.applyBaseBranch(viewModel.baseBranchInput)
                        }

                    Button("Compare") {
                        viewModel.applyBaseBranch(viewModel.baseBranchInput)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var contentArea: some View {
        if viewModel.directoryURL == nil {
            emptyState(
                symbol: "folder.badge.questionmark",
                title: "No folder selected",
                message: "Select a project folder to inspect Git changes."
            )
        } else if viewModel.isNotRepository {
            emptyState(
                symbol: "folder",
                title: "Not a Git repository",
                message: "Git actions and diff comparisons are hidden for plain folders."
            )
        } else if let errorMessage = viewModel.errorMessage {
            errorState(message: errorMessage)
        } else if let changeSet = viewModel.changeSet {
            if changeSet.changes.isEmpty && changeSet.patch.isEmpty {
                emptyState(
                    symbol: "checkmark.circle",
                    title: "No changes",
                    message: "No edits detected for \(changeSet.comparison.displayTitle)."
                )
            } else {
                changesAndPatchView(changeSet)
            }
        } else if viewModel.isLoading {
            VStack(spacing: 8) {
                ProgressView()
                Text("Inspecting repository…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            emptyState(
                symbol: "doc.text.magnifyingglass",
                title: "Ready to inspect",
                message: "Refresh to inspect repository changes."
            )
        }
    }

    private func changesAndPatchView(_ changeSet: GitChangeSet) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            summaryStrip(changeSet)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(changeSet.changes) { change in
                        changeRow(change)
                    }
                }
                .padding(6)
            }
            .frame(minHeight: 80, maxHeight: 190)
            .background(Color(theme.surfaceColorName), in: CoCoRadii.shape(Self.cardRadius))
            .overlay {
                CoCoRadii.shape(Self.cardRadius)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }

            if !viewModel.patchLines.isEmpty {
                patchSection(changeSet)
            } else if changeSet.changes.allSatisfy({ $0.status == .untracked || $0.isBinary }) {
                Text("No textual diff available for untracked or binary files.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func summaryStrip(_ changeSet: GitChangeSet) -> some View {
        HStack(spacing: 8) {
            let count = changeSet.changes.count
            Text("\(count) \(count == 1 ? "file" : "files")")
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)

            if viewModel.totalAdditions > 0 {
                Text("+\(viewModel.totalAdditions)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(Color.green.legible(in: colorScheme))
            }

            if viewModel.totalDeletions > 0 {
                Text("-\(viewModel.totalDeletions)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(Color.red.legible(in: colorScheme))
            }

            Spacer(minLength: 4)

            if changeSet.hasConflicts {
                StatusPill(title: "Conflicts", color: .red)
            }

            if changeSet.isTruncated || viewModel.isPatchLineCapped {
                StatusPill(title: "Truncated", color: .orange)
            }
        }
    }

    private func changeRow(_ change: GitFileChange) -> some View {
        let isSelected = viewModel.selectedChangeID == change.id
        let fileURL = URL(fileURLWithPath: change.path)
        let fileName = fileURL.lastPathComponent
        let parentPath = fileURL.deletingLastPathComponent().path(percentEncoded: false)
        let displayParent = parentPath == "/" || parentPath == "." ? nil : parentPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        return Button {
            viewModel.selectedChangeID = change.id
        } label: {
            HStack(alignment: .center, spacing: 8) {
                Text(change.status.shortCode)
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(statusColor(change.status).legible(in: colorScheme))
                    .frame(width: 14, alignment: .center)

                VStack(alignment: .leading, spacing: 1) {
                    if let oldPath = change.oldPath {
                        Text("\(oldPath) → \(change.path)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text(fileName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if let displayParent, !displayParent.isEmpty {
                            Text(displayParent)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }
                }

                Spacer(minLength: 4)

                if change.isBinary {
                    StatusPill(title: "Binary", color: .secondary)
                } else {
                    HStack(spacing: 4) {
                        if let additions = change.additions, additions > 0 {
                            Text("+\(additions)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Color.green.legible(in: colorScheme))
                        }
                        if let deletions = change.deletions, deletions > 0 {
                            Text("-\(deletions)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Color.red.legible(in: colorScheme))
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? accent.opacity(0.14) : Color.clear,
                in: CoCoRadii.shape(CoCoRadii.concentric(outer: Self.cardRadius, padding: 6))
            )
        }
        .buttonStyle(.plain)
    }

    private func patchSection(_ changeSet: GitChangeSet) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Diff")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if changeSet.isTruncated {
                    Text("Output truncated at size limit")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else if viewModel.isPatchLineCapped {
                    Text("Showing first \(GitChangesViewModel.maxRenderedPatchLines) lines")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }

            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(viewModel.patchLines) { line in
                        Text(line.text.isEmpty ? " " : line.text)
                            .font(Font(typography.family.nsFont(size: 11) as CTFont).weight(line.kind == .fileHeader ? .semibold : .regular))
                            .foregroundStyle(patchForeground(line.kind))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(patchBackground(line.kind))
                            .textSelection(.enabled)
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(theme.surfaceColorName))
            .clipShape(CoCoRadii.shape(Self.cardRadius))
            .overlay {
                CoCoRadii.shape(Self.cardRadius)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Worktrees

    private var worktreesSection: some View {
        DisclosureGroup(isExpanded: $isWorktreesExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(viewModel.worktrees) { worktree in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: worktree.isBare ? "archivebox" : "square.stack.3d.down.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(worktree.branchName ?? (worktree.headCommit.map { String($0.prefix(7)) } ?? "Detached"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if worktree.isPrimary {
                                    StatusPill(title: "Primary", color: accent)
                                }
                                if worktree.isLocked {
                                    StatusPill(title: "Locked", color: .orange)
                                }
                                if worktree.isBare {
                                    StatusPill(title: "Bare", color: .secondary)
                                }
                            }

                            Text(worktree.path.path(percentEncoded: false))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer(minLength: 4)
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.top, 4)
        } label: {
            HStack(spacing: 6) {
                Text("Worktrees")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("\(viewModel.worktrees.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                Spacer()
                Text("Read-only")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(theme.surfaceColorName), in: CoCoRadii.shape(Self.cardRadius))
        .overlay {
            CoCoRadii.shape(Self.cardRadius)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    // MARK: - Helpers

    private func emptyState(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    private func errorState(message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24))
                .foregroundStyle(.orange)
            Text("Unable to inspect Git changes")
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") {
                viewModel.refresh()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    private func statusColor(_ status: GitFileChange.Status) -> Color {
        switch status {
        case .modified:   .orange
        case .added:      .green
        case .deleted:    .red
        case .renamed:    .blue
        case .untracked:  .secondary
        case .conflicted: .red
        }
    }

    private func patchForeground(_ kind: GitChangesViewModel.PatchLine.Kind) -> Color {
        switch kind {
        case .context:    .primary
        case .addition:   Color.green.legible(in: colorScheme)
        case .deletion:   Color.red.legible(in: colorScheme)
        case .hunkHeader: accent
        case .fileHeader: .secondary
        }
    }

    private func patchBackground(_ kind: GitChangesViewModel.PatchLine.Kind) -> Color {
        switch kind {
        case .addition:   Color.green.opacity(0.10)
        case .deletion:   Color.red.opacity(0.10)
        case .hunkHeader: accent.opacity(0.08)
        default:          .clear
        }
    }
}

// MARK: - Previews

private nonisolated struct PreviewGitWorkspaceService: GitWorkspaceServing {
    let mode: Mode

    nonisolated enum Mode: Sendable {
        case populated
        case nonRepository
    }

    func inspect(at directoryURL: URL) async throws(GitError) -> GitWorkspace {
        switch mode {
        case .nonRepository:
            throw .notRepository
        case .populated:
            return GitWorkspace(
                rootURL: directoryURL,
                commonDirURL: directoryURL.appendingPathComponent(".git"),
                branchName: "feature/git-inspector",
                headCommit: "8f3c2a1b4d5e6f708192a3b4c5d6e7f8091a2b3c",
                isDetached: false,
                isUnborn: false
            )
        }
    }

    func changes(in workspace: GitWorkspace, comparison: GitComparison) async throws(GitError) -> GitChangeSet {
        GitChangeSet(
            comparison: comparison,
            changes: [
                GitFileChange(
                    path: "CoCo/Engine/Git/GitWorkspaceService.swift",
                    oldPath: nil,
                    status: .modified,
                    additions: 18,
                    deletions: 4,
                    isBinary: false
                ),
                GitFileChange(
                    path: "CoCo/Views/Conversation/Inspector/GitChangesView.swift",
                    oldPath: nil,
                    status: .added,
                    additions: 240,
                    deletions: 0,
                    isBinary: false
                ),
                GitFileChange(
                    path: "CoCo/Assets/banner.png",
                    oldPath: nil,
                    status: .modified,
                    additions: nil,
                    deletions: nil,
                    isBinary: true
                ),
                GitFileChange(
                    path: "docs/notes-renamed.md",
                    oldPath: "docs/notes.md",
                    status: .renamed,
                    additions: 2,
                    deletions: 1,
                    isBinary: false
                ),
                GitFileChange(
                    path: "scratch/draft.txt",
                    oldPath: nil,
                    status: .untracked,
                    additions: nil,
                    deletions: nil,
                    isBinary: false
                ),
            ],
            patch: """
            diff --git a/CoCo/Engine/Git/GitWorkspaceService.swift b/CoCo/Engine/Git/GitWorkspaceService.swift
            index 1234567..89abcdef 100644
            --- a/CoCo/Engine/Git/GitWorkspaceService.swift
            +++ b/CoCo/Engine/Git/GitWorkspaceService.swift
            @@ -10,4 +10,6 @@ nonisolated final class GitWorkspaceService {
                 static let inspectTimeout: TimeInterval = 5
                 static let diffTimeout: TimeInterval = 15
            -    static let maxPatchBytes: Int = 2 * 1024 * 1024
            +    static let maxPatchBytes: Int = 4 * 1024 * 1024
            +    static let maxStderrBytes: Int = 64 * 1024
             }
            """,
            isTruncated: false,
            hasConflicts: false
        )
    }

    func worktrees(in workspace: GitWorkspace) async throws(GitError) -> [GitWorktree] {
        [
            GitWorktree(
                path: workspace.rootURL,
                branchName: "feature/git-inspector",
                headCommit: "8f3c2a1b4d5e6f708192a3b4c5d6e7f8091a2b3c",
                isLocked: false,
                isBare: false,
                isPrimary: true
            ),
            GitWorktree(
                path: URL(fileURLWithPath: "/Users/developer/Projects/CoCo-review"),
                branchName: "main",
                headCommit: "1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c",
                isLocked: true,
                isBare: false,
                isPrimary: false
            ),
        ]
    }
}

#Preview("Git Inspector · Dark") {
    let viewModel = GitChangesViewModel(service: PreviewGitWorkspaceService(mode: .populated))
    GitChangesView(viewModel: viewModel)
        .frame(width: 420, height: 640)
        .preferredColorScheme(.dark)
        .task {
            viewModel.load(directoryURL: URL(fileURLWithPath: "/Users/developer/Projects/CoCo"))
        }
}

#Preview("Git Inspector · Light") {
    let viewModel = GitChangesViewModel(service: PreviewGitWorkspaceService(mode: .populated))
    GitChangesView(viewModel: viewModel)
        .frame(width: 420, height: 640)
        .preferredColorScheme(.light)
        .task {
            viewModel.load(directoryURL: URL(fileURLWithPath: "/Users/developer/Projects/CoCo"))
        }
}
#endif
