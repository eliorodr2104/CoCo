#if os(macOS)
import Foundation

/// MCP servers set up inside onboarding, stored in the same place as the ones from Settings.
extension OnboardingViewModel {

    /// Opened from Workspace & Tools and part of that stage, so it never moves the progress.
    func goToMCP() {
        cancelRunningVerification()
        isMCPEditorOpen = false
        phase = .mcp
    }

    /// Opens the row of `server`, or the one that adds a new server. What was already written there
    /// is still there, unless the server has changed since.
    func openMCPEditor(_ server: MCPServerConfig? = nil) {
        if mcpDraft.original != server {
            mcpDraft = server.map(MCPServerDraft.init(editing:)) ?? MCPServerDraft()
        }
        isMCPEditorOpen = true
    }

    /// Closes the open row and drops what was written in it.
    func closeMCPEditor() {
        isMCPEditorOpen = false
        mcpDraft        = MCPServerDraft()
    }

    func reloadMCPServers() async {
        configuredMCPServers = await storedMCPServers()
    }

    func toggleMCPServer(_ serverID: UUID) async {
        await updateMCPServers { servers in
            guard let index = servers.firstIndex(where: { $0.id == serverID }) else { return }
            servers[index].isEnabled.toggle()
        }
    }

    /// Adds the server being written, or replaces the one being edited, and closes its row.
    @discardableResult
    func saveMCPDraft() async -> Bool {
        let draft = mcpDraft
        let id    = draft.original?.id ?? UUID()
        let result: MCPServerDraft.Result
        do {
            result = try draft.result(
                id    : id,
                others: await storedMCPServers()
            )
        } catch {
            mcpProblem = error
            return false
        }

        if let ref = result.secretRef {
            let secret = draft.secretValue.trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                try KeychainSecretStore.setSecret(secret, forRef: ref)
            } catch {
                mcpProblem = .secretNotSaved(error)
                return false
            }
        }
        let isSaved = await updateMCPServers { servers in
            if let index = servers.firstIndex(where: { $0.id == id }) {
                // Its switch stays usable while it is edited.
                let isEnabled = servers[index].isEnabled
                servers[index]           = result.server
                servers[index].isEnabled = isEnabled
            } else {
                servers.append(result.server)
            }
            // Together with the list, so the row closes on the server it now shows.
            closeMCPEditor()
        }
        // The file still names the earlier ones until it is written.
        guard isSaved else { return true }

        // Secrets the edited server no longer uses would otherwise stay in the Keychain forever.
        for ref in (draft.original?.secretRefs ?? []).subtracting(result.server.secretRefs) {
            KeychainSecretStore.deleteSecret(forRef: ref)
        }
        return true
    }

    func removeMCPServer(_ server: MCPServerConfig) async {
        let isSaved = await updateMCPServers { servers in
            servers.removeAll { $0.id == server.id }
        }
        if isSaved {
            for ref in server.secretRefs {
                KeychainSecretStore.deleteSecret(forRef: ref)
            }
        }
        if mcpDraft.original?.id == server.id {
            closeMCPEditor()
        }
    }

    /// Always starts from what is stored, as Settings may have changed it since. False when it could not be saved,
    /// which the list then says.
    @discardableResult
    private func updateMCPServers(_ change: (inout [MCPServerConfig]) -> Void) async -> Bool {
        var servers = await storedMCPServers()
        change(&servers)
        configuredMCPServers = servers
        do {
            try await services.acpRegistry.setMCPServers(servers)
            mcpSaveError = nil
            return true
        } catch {
            mcpSaveError = "Your servers work until you quit CoCo, but could not be saved. \(error.localizedDescription)"
            return false
        }
    }

    private func storedMCPServers() async -> [MCPServerConfig] {
        await services.restoration?.value
        let stored = await services.acpRegistry.currentMCPServers()
        return preservesSeededMCP && stored.isEmpty ? configuredMCPServers : stored
    }
}
#endif
