#if os(macOS)
import SwiftUI

/// Full-window screen inside Workspace & Tools to add, edit and remove MCP servers. There is one
/// card, the list: a server is written in its own row, which opens in place, and the footer's button
/// saves it.
struct OnboardingMCPView: View {

    @Bindable
    var viewModel: OnboardingViewModel

    let isWide      : Bool
    /// Shared with the Workspace card this list opens from.
    let boxNamespace: Namespace.ID?
    let onBack      : () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private static let addRowID = "add"

    private var draft: MCPServerDraft { viewModel.mcpDraft }

    private var animation: Animation {
        reducesMotion
            ? .linear(duration: 0.12)
            : .onboardingBox
    }

    private var openRow: AnyHashable? {
        guard viewModel.isMCPEditorOpen else { return nil }
        return draft.original.map { AnyHashable($0.id) } ?? AnyHashable(Self.addRowID)
    }

    var body: some View {
        OnboardingStageScaffold(
            title       : "MCP Servers",
            subtitle    : "Give your agents more tools. Servers apply to new sessions.",
            backHelp    : "Back to workspace and tools",
            scrollTarget: openRow,
            onBack      : onBack
        ) { _ in
            OnboardingSection(
                title       : "Your Servers",
                boxNamespace: boxNamespace
            ) {
                ForEach(viewModel.configuredMCPServers) { server in
                    serverRow(server)
                        .id(AnyHashable(server.id))
                    Divider()
                        .padding(.leading, OnboardingLayout.cardInset)
                }
                addRow
                    .id(AnyHashable(Self.addRowID))
            }

            if let error = viewModel.mcpSaveError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .animation(animation, value: openRow)
        .animation(animation, value: draft.endpoint.isEmpty)
        .animation(animation, value: draft.isRemote)
        .animation(animation, value: draft.effectiveRemote)
        .animation(animation, value: draft.savedValues.count)
        .animation(animation, value: draft.keepsSavedValues)
        .animation(animation, value: draft.savedValuesNotice)
        .animation(animation, value: viewModel.mcpProblem)
        .animation(animation, value: viewModel.configuredMCPServers)
        .task {
            await viewModel.reloadMCPServers()
        }
    }

    // MARK: - Actions

    private func save() {
        Task { await viewModel.saveMCPDraft() }
    }

    // MARK: - Rows

    private func serverRow(_ server: MCPServerConfig) -> some View {
        let isFirst = server.id == viewModel.configuredMCPServers.first?.id
        return row(isOpen: openRow == AnyHashable(server.id), isFirst: isFirst, isLast: false) { openDraft in
            OnboardingMCPServerRow(
                server  : server,
                draft   : openDraft,
                onToggle: {
                    Task { await viewModel.toggleMCPServer(server.id) }
                },
                onEdit  : { viewModel.openMCPEditor(server) },
                onSave  : save,
                onCancel: viewModel.closeMCPEditor,
                onDelete: {
                    Task { await viewModel.removeMCPServer(server) }
                }
            )
        }
    }

    private var addRow: some View {
        let isEmpty = viewModel.configuredMCPServers.isEmpty
        return row(isOpen: openRow == AnyHashable(Self.addRowID), isFirst: isEmpty, isLast: true) { openDraft in
            OnboardingMCPAddRow(
                isListEmpty: isEmpty,
                isFirst    : isEmpty,
                draft      : openDraft,
                onOpen     : { viewModel.openMCPEditor() },
                onSave     : save,
                onCancel   : viewModel.closeMCPEditor
            )
        }
    }

    /// A row that grows to hold the form. Its header is the same view open or closed.
    private func row(
        isOpen : Bool,
        isFirst: Bool,
        isLast : Bool,
        header : (MCPServerDraft?) -> some View
    ) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius    : isFirst ? 12 : 0,
            bottomLeadingRadius : isLast ? 12 : 0,
            bottomTrailingRadius: isLast ? 12 : 0,
            topTrailingRadius   : isFirst ? 12 : 0,
            style               : .continuous
        )

        return VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            header(isOpen ? draft : nil)

            if isOpen {
                OnboardingMCPServerForm(
                    draft  : editedDraft,
                    problem: viewModel.mcpProblem,
                    isWide : isWide
                )
                .transition(.opacity)
            }
        }
        .background(Color.primary.opacity(isOpen ? 0.03 : 0), in: shape)
        // Cuts the form at the row's edge while the row is still growing or closing.
        .clipShape(shape)
    }

    /// The draft while its row is open. A closing form keeps the last values it showed instead of
    /// emptying on its way out, and what its field commits as it loses focus is ignored: the draft
    /// may already belong to another row.
    private var editedDraft: Binding<MCPServerDraft> {
        let shown     = draft
        let isCurrent = {
            viewModel.isMCPEditorOpen && viewModel.mcpDraft.original?.id == shown.original?.id
        }
        return Binding(
            get: { isCurrent() ? viewModel.mcpDraft : shown },
            set: { newDraft in
                if isCurrent() {
                    viewModel.mcpDraft = newDraft
                }
            }
        )
    }
}
#endif
