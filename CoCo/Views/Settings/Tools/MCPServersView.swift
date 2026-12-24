#if os(macOS)
import SwiftUI

/// Manages persisted global MCP server definitions (`stdio`, `http`, `sse`) with Keychain-backed
/// secret references and live bridge compatibility badges (`COCO-005`).
struct MCPServersView: View {

    private enum TransportKind: String, CaseIterable, Identifiable {
        case stdio = "Stdio"
        case http  = "HTTP"
        case sse   = "SSE"

        var id: String { rawValue }
    }

    let services: AppServices

    @State
    private var servers: [MCPServerConfig] = []

    @State
    private var transportKind: TransportKind = .stdio

    @State
    private var nameDraft = ""

    @State
    private var commandDraft = ""

    @State
    private var argsDraft = ""

    @State
    private var urlDraft = ""

    @State
    private var secretHeaderName = "Authorization"

    @State
    private var secretHeaderValue = ""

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
                Picker("Transport", selection: $transportKind) {
                    ForEach(TransportKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Name", text: $nameDraft)

                switch transportKind {
                case .stdio:
                    monospacedField("Command", text: $commandDraft)
                    monospacedField("Arguments (one per line or space-separated)", text: $argsDraft)
                case .http, .sse:
                    monospacedField("Endpoint URL (https://…)", text: $urlDraft)
                    TextField("Secret Header Name", text: $secretHeaderName)
                    SecureField("Secret Value (stored in Keychain)", text: $secretHeaderValue)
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
                Text("Servers apply to new sessions. Badges show which bridges can use each one.")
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
                if hasKeychainSecret(server) {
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

    private func hasKeychainSecret(_ server: MCPServerConfig) -> Bool {
        switch server.transport {
        case .stdio(_, _, let env):
            env.values.contains(where: KeychainSecretStore.isReference)
        case .http(_, let headers), .sse(_, let headers):
            headers.values.contains(where: KeychainSecretStore.isReference)
        }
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
        let trimmedName = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            validationError = "Server name is required."
            return
        }
        if servers.contains(where: { $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame }) {
            validationError = "A server named “\(trimmedName)” already exists."
            return
        }

        let serverID = UUID()
        let transport: MCPServerConfig.Transport
        switch transportKind {
        case .stdio:
            let command = commandDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !command.isEmpty else {
                validationError = "Stdio command cannot be empty."
                return
            }
            let args = argsDraft
                .split(whereSeparator: { $0.isNewline || $0 == " " })
                .map(String.init)
            transport = .stdio(
                command: command,
                args   : args,
                env    : [:]
            )

        case .http, .sse:
            let rawURL = urlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: rawURL),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  url.host != nil else {
                validationError = "Enter a valid http:// or https:// endpoint URL."
                return
            }
            var headers: [String: String] = [:]
            let trimmedHeader = secretHeaderName.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedSecret = secretHeaderValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedHeader.isEmpty, !trimmedSecret.isEmpty {
                let ref = KeychainSecretStore.referenceKey(for: serverID, field: trimmedHeader)
                guard KeychainSecretStore.setSecret(trimmedSecret, forRef: ref) else {
                    validationError = "Could not store secret in macOS Keychain."
                    return
                }
                headers[trimmedHeader] = ref
            }
            transport = transportKind == .http
                ? .http(url: url, headers: headers)
                : .sse(url: url, headers: headers)
        }

        let config = MCPServerConfig(
            id       : serverID,
            name     : trimmedName,
            transport: transport,
            isEnabled: true
        )
        servers.append(config)
        await services.acpRegistry.setMCPServers(servers)

        nameDraft         = ""
        commandDraft      = ""
        argsDraft         = ""
        urlDraft          = ""
        secretHeaderValue = ""
        validationError   = nil
    }

    private func setEnabled(
        _ enabled: Bool,
        for id   : UUID
    ) async {
        guard let index = servers.firstIndex(where: { $0.id == id }) else { return }
        servers[index].isEnabled = enabled
        await services.acpRegistry.setMCPServers(servers)
    }

    private func remove(server: MCPServerConfig) async {
        switch server.transport {
        case .stdio(_, _, let env):
            for value in env.values where KeychainSecretStore.isReference(value) {
                KeychainSecretStore.deleteSecret(forRef: value)
            }
        case .http(_, let headers), .sse(_, let headers):
            for value in headers.values where KeychainSecretStore.isReference(value) {
                KeychainSecretStore.deleteSecret(forRef: value)
            }
        }
        servers.removeAll { $0.id == server.id }
        await services.acpRegistry.setMCPServers(servers)
    }
}

#Preview("MCP Servers · Dark") {
    MCPServersView(services: .makePreviewServices())
        .frame(width: 580, height: 520)
        .preferredColorScheme(.dark)
}
#endif
