#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// A new worktree before it is made: the branch, what it starts from, and the folder it goes in, all of it in sight.
struct NewWorktreeForm: View {

    let changes: GitChangesViewModel
    /// The commit it was asked for from; nil offers the branches.
    let origin : GitHistory.Commit?
    let onEnd  : () -> Void

    @State
    private var branch = ""

    @State
    private var base = ""

    /// The folder it goes in, when it is not the one that is offered.
    @State
    private var parent: URL?

    @State
    private var isChoosing = false

    @FocusState
    private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Name of the new branch", text: $branch)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .autocorrectionDisabled()
                .focused($isWriting)
                .onSubmit(create)
                .modifier(CoCoFieldChrome(title: "New branch", error: nil, isFocused: $isWriting))

            fact("From") {
                if let origin {
                    Text("\(origin.hash.prefix(7))  \(origin.subject)")
                        .truncationMode(.tail)
                } else if changes.bases.count > 1 {
                    Picker("From", selection: $base) {
                        ForEach(changes.bases, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                } else {
                    Text(changes.bases.first ?? "")
                }
            }

            fact("Folder") {
                Text(folder.map { ($0.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath } ?? "Named after the branch")
                    .foregroundStyle(folder == nil ? .secondary : .primary)
                    .truncationMode(.head)
                    .help(folder?.path(percentEncoded: false) ?? "")
                Spacer(minLength: 0)
                GlyphButton(symbol: "folder", label: "Choose where", help: "Put it in another folder…") { isChoosing = true }
            }

            HStack(spacing: 8) {
                if changes.isChangingWorktrees {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer(minLength: 0)
                Button("Cancel", action: onEnd)
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: create)
                    .buttonStyle(.borderedProminent)
                    .disabled(folder == nil || changes.isChangingWorktrees)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .padding(14)
        .background(Color.primary.opacity(0.05), in: CoCoRadii.shape(CoCoRadii.card))
        .onAppear {
            base      = changes.bases.first ?? ""
            isWriting = true
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { parent = url }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("New worktree")
    }

    private func fact(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
            value()
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .frame(minHeight: 24)
    }

    private var name: String { branch.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Where it goes, as soon as it has a name.
    private var folder: URL? {
        guard !name.isEmpty, let checkout = changes.checkouts.first?.path ?? changes.workspace?.rootURL else { return nil }

        let offered = GitNewWorktree.folder(for: name, beside: checkout)
        return parent.map { $0.appending(path: offered.lastPathComponent, directoryHint: .isDirectory) } ?? offered
    }

    private func create() {
        guard let folder, !changes.isChangingWorktrees else { return }

        let worktree = GitNewWorktree(branch: name, base: origin?.hash ?? base, folder: folder)
        Task {
            if await changes.add(worktree) { onEnd() }
        }
    }
}
#endif
