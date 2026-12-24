#if os(macOS)
import SwiftUI

/// Changes a server there is. The draft keeps saved values with the server they were given for, unless the person
/// sends them to another.
struct MCPServerEditSheet: View {

    let server: MCPServerConfig
    /// Says what is wrong; nil once it is saved.
    let onSave: (MCPServerDraft) async -> MCPServerDraft.Problem?

    @State
    private var draft: MCPServerDraft

    @State
    private var problem: MCPServerDraft.Problem?

    init(
        server: MCPServerConfig,
        onSave: @escaping (MCPServerDraft) async -> MCPServerDraft.Problem?
    ) {
        self.server = server
        self.onSave = onSave
        _draft      = State(initialValue: MCPServerDraft(editing: server))
    }

    var body: some View {
        MCPServerSheet(title: "Edit \(server.name)", doneTitle: "Save", error: nil) {
            problem = await onSave(draft)
            return problem == nil
        } fields: {
            OnboardingMCPServerForm(draft: $draft, problem: problem, isWide: false)
                // The sheet has margins of its own.
                .padding(.horizontal, -OnboardingLayout.cardInset)
                .padding(.bottom, -OnboardingLayout.cardInset)
        }
    }
}
#endif
