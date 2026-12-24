#if os(macOS)
import SwiftUI

/// Manages persisted global MCP server definitions (`stdio`, `http`, `sse`) with Keychain-backed
/// secret references, and tells which agents can use each (`COCO-005`).
struct MCPServersView: View {

    let services: AppServices

    @State
    private var servers: [MCPServerConfig] = []

    @State
    private var openServer: UUID?

    @State
    private var isAdding = false

    @State
    private var edited: MCPServerConfig?

    /// The list could not be written to disk.
    @State
    private var saveError: String?

    @Environment(\.settingsArrival)
    private var arrival

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : SettingsItem.mcpServers.title,
                footer: "Changes apply to new sessions.",
                item  : .mcpServers
            ) {
                Button("Add Server", systemImage: "plus") { isAdding = true }
                    .settingsLanding(.addMCPServer, cornerRadius: CoCoRadii.control)
            } content: {
                if let saveError {
                    SettingsNotice(error: saveError)
                }
                if servers.isEmpty {
                    Text("No servers yet.")
                        .font(.system(size: 13))
                        .foregroundStyle(SettingsInk.quiet)
                        .settingsBlock()
                } else {
                    ForEach(servers) { server in
                        MCPServerRow(server: server, servers: servers, isOpen: openServer == server.id) {
                            openServer = openServer == server.id ? nil : server.id
                        } onToggle: { isEnabled in
                            Task { await setEnabled(isEnabled, for: server.id) }
                        } onEdit: {
                            edited = server
                        } onDelete: {
                            Task { await remove(server: server) }
                        }
                    }
                }
            }
            .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: openServer)
        }
        .task {
            servers = await services.acpRegistry.currentMCPServers()
        }
        .onChange(of: arrival, initial: true) {
            if arrival?.item == .addMCPServer { isAdding = true }
        }
        .sheet(isPresented: $isAdding) {
            MCPServerAddSheet(onAdd: add)
        }
        .sheet(item: $edited) { server in
            MCPServerEditSheet(server: server) { await save($0, over: server) }
        }
    }

    /// What is wrong with it; nil once it is in the list.
    private func add(_ form: MCPServerForm) async -> String? {
        do {
            let (server, secrets) = try form.result(
                id    : UUID(),
                others: await services.acpRegistry.currentMCPServers()
            )
            do {
                for (ref, secret) in secrets {
                    try KeychainSecretStore.setSecret(secret, forRef: ref)
                }
            } catch {
                secrets.keys.forEach { KeychainSecretStore.deleteSecret(forRef: $0) }
                throw MCPServerDraft.Problem.secretNotSaved(error)
            }
            await update { $0.append(server) }
            return nil
        } catch let problem as MCPServerDraft.Problem {
            return problem.message
        } catch {
            return error.localizedDescription
        }
    }

    /// What is wrong with it; nil once it is in the list.
    private func save(
        _ draft      : MCPServerDraft,
        over original: MCPServerConfig
    ) async -> MCPServerDraft.Problem? {
        let result: MCPServerDraft.Result
        do {
            result = try draft.result(
                id    : original.id,
                others: await services.acpRegistry.currentMCPServers()
            )
        } catch {
            return error
        }

        if let ref = result.secretRef {
            let secret = draft.secretValue.trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                try KeychainSecretStore.setSecret(secret, forRef: ref)
            } catch {
                return .secretNotSaved(error)
            }
        }

        let isSaved = await update { servers in
            guard let index = servers.firstIndex(where: { $0.id == original.id }) else {
                servers.append(result.server)
                return
            }
            // It may have been switched elsewhere since.
            let isEnabled = servers[index].isEnabled
            servers[index]           = result.server
            servers[index].isEnabled = isEnabled
        }
        // The file still names the earlier ones until it is written.
        guard isSaved else { return nil }

        // Secrets the server no longer uses would otherwise stay in the Keychain forever.
        for ref in original.secretRefs.subtracting(result.server.secretRefs) {
            KeychainSecretStore.deleteSecret(forRef: ref)
        }
        return nil
    }

    private func setEnabled(
        _ enabled: Bool,
        for id   : UUID
    ) async {
        await update { servers in
            guard let index = servers.firstIndex(where: { $0.id == id }) else { return }
            servers[index].isEnabled = enabled
        }
    }

    private func remove(server: MCPServerConfig) async {
        // Until the file is written it still names them.
        guard await update({ $0.removeAll { $0.id == server.id } }) else { return }

        for ref in server.secretRefs {
            KeychainSecretStore.deleteSecret(forRef: ref)
        }
    }

    /// Changes the servers everyone uses, as they are now: the onboarding may have added some since this opened.
    /// False when they could not be saved.
    @discardableResult
    private func update(_ change: @escaping @Sendable (inout [MCPServerConfig]) -> Void) async -> Bool {
        saveError = nil
        do {
            try await services.acpRegistry.updateMCPServers(change)
        } catch {
            saveError = "Your servers work until you quit CoCo, but could not be saved. \(error.localizedDescription)"
        }
        servers = await services.acpRegistry.currentMCPServers()
        return saveError == nil
    }
}

#Preview("MCP Servers · Dark") {
    MCPServersView(services: .makePreviewServices())
        .frame(width: 640, height: 640)
        .preferredColorScheme(.dark)
}
#endif
