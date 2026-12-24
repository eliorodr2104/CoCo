#if os(macOS)
import SwiftUI

/// Manages persisted global MCP server definitions (`stdio`, `http`, `sse`) with Keychain-backed
/// secret references and live bridge compatibility badges (`COCO-005`).
struct MCPServersView: View {

    let services: AppServices

    @State
    private var servers: [MCPServerConfig] = []

    @State
    private var form = MCPServerForm()

    @State
    private var validationError: String?

    var body: some View {
        Form {
            Section("Configured Servers") {
                if servers.isEmpty {
                    Text("No MCP servers configured. Add a stdio, HTTP, or SSE server below.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(servers) { server in
                        serverRow(server)
                    }
                }
            }

            Section {
                Picker("Transport", selection: $form.kind) {
                    ForEach(MCPServerForm.Kind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Name", text: $form.name)

                switch form.kind {
                case .stdio:
                    monospacedField("Command", text: $form.command)
                    monospacedField("Arguments (quote the ones with spaces)", text: $form.arguments)
                    ForEach($form.variables) { variable in
                        variableRow(variable)
                    }
                    Button("Add Environment Variable") {
                        form.variables.append(MCPServerForm.Variable())
                    }
                    .controlSize(.small)
                case .http, .sse:
                    monospacedField("Endpoint URL (https://…)", text: $form.url)
                    TextField("Secret Header Name", text: $form.headerName)
                    SecureField("Secret Value (stored in Keychain)", text: $form.headerValue)
                }

                if let validationError {
                    Text(validationError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Button("Add Server") {
                    Task { await addServer() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } header: {
                Text("Add MCP Server")
            } footer: {
                Text(
                    "Servers apply to new sessions. Badges show which bridges can use each one. Give tokens as environment "
                        + "variables or headers, which are stored in the Keychain: arguments are saved as they are."
                )
            }
        }
        .formStyle(.grouped)
        .task {
            servers = await services.acpRegistry.currentMCPServers()
        }
    }

    /// A form field whose value is monospaced while its label keeps the form's font.
    private func monospacedField(
        _ title: String,
        text   : Binding<String>
    ) -> some View {
        LabeledContent(title) {
            TextField(title, text: text)
                .labelsHidden()
                .font(.system(.body, design: .monospaced))
        }
    }

    private func variableRow(_ variable: Binding<MCPServerForm.Variable>) -> some View {
        HStack {
            TextField("Variable", text: variable.name, prompt: Text("API_KEY"))
                .font(.system(.body, design: .monospaced))
            SecureField("Value", text: variable.value, prompt: Text("Stored in Keychain"))
            Button {
                form.variables.removeAll { $0.id == variable.wrappedValue.id }
            } label: {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Remove this variable")
            .accessibilityLabel("Remove variable \(variable.wrappedValue.name)")
        }
        .labelsHidden()
    }

    private func serverRow(_ server: MCPServerConfig) -> some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            HStack {
                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(server.name)
                        .font(.callout.weight(.medium))
                    Text(transportSummary(server.transport))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Toggle(
                    "Enabled",
                    isOn: Binding(
                        get: { server.isEnabled },
                        set: { newValue in
                            Task { await setEnabled(newValue, for: server.id) }
                        }
                    )
                )
                .labelsHidden()
                Button {
                    Task { await remove(server: server) }
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Delete MCP server")
                .accessibilityLabel("Delete \(server.name)")
            }

            HStack(spacing: 6) {
                compatibilityBadge(for: server, bridge: .acp, label: "ACP")
                compatibilityBadge(for: server, bridge: .claudeCLI, label: "Claude")
                compatibilityBadge(for: server, bridge: .codexCLI, label: "Codex")
                if !server.secretRefs.isEmpty {
                    Label("Keychain", systemImage: "key.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func compatibilityBadge(
        for server: MCPServerConfig,
        bridge    : ACPAgentProfile.BridgeKind,
        label     : String
    ) -> some View {
        let state = MCPServerResolver.resolve(
            global : servers,
            project: [],
            bridge : bridge
        )
        .first { $0.id == server.id }?.state ?? .disabled

        let (text, color): (String, Color) = switch state {
        case .active where bridge == .acp && server.isRemote:
            // Each agent says so when it connects, and is not given the server otherwise.
            ("\(label) · If Supported", .secondary)
        case .active:       ("\(label) · Active", .green)
        case .disabled:     ("\(label) · Off", .secondary)
        case .unsupported:  ("\(label) · Unsupported", .orange)
        case .invalid:      ("\(label) · Invalid", .red)
        }

        return StatusPill(title: text, color: color)
    }

    private func transportSummary(_ transport: MCPServerConfig.Transport) -> String {
        switch transport {
        case .stdio(let command, let args, _):
            ([command] + args).joined(separator: " ")
        case .http(let url, _):
            "HTTP · \(url.absoluteString)"
        case .sse(let url, _):
            "SSE · \(url.absoluteString)"
        }
    }

    private func addServer() async {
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
            form = MCPServerForm()
            await update { $0.append(server) }
        } catch let problem as MCPServerDraft.Problem {
            validationError = problem.message
        } catch {
            validationError = error.localizedDescription
        }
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
        validationError = nil
        do {
            try await services.acpRegistry.updateMCPServers(change)
        } catch {
            validationError = "Your servers work until you quit CoCo, but could not be saved. \(error.localizedDescription)"
        }
        servers = await services.acpRegistry.currentMCPServers()
        return validationError == nil
    }
}

#Preview("MCP Servers · Dark") {
    MCPServersView(services: .makePreviewServices())
        .frame(width: 580, height: 520)
        .preferredColorScheme(.dark)
}
#endif
