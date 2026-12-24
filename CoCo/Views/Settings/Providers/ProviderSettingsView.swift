#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Discovers local ACP/CLI executables and lets users inspect, override, or reset persisted
/// launch profiles (`COCO-002`).
struct ProviderSettingsView: View {

    private enum Item: Hashable {
        case provider(ModelProvider)
        case cliProxy
    }

    let services: AppServices

    @State
    private var results: [ProviderDiscoveryResult] = []

    @State
    private var profiles: [ModelProvider: ACPAgentProfile] = [:]

    @State
    private var selectedItem: Item? = .provider(.antigravity)

    @State
    private var executableDraft: String = ""

    @State
    private var argumentsDraft: String = ""

    @State
    private var errorMessage: String?

    @State
    private var isRefreshing = false

    @State
    private var isExecutablePickerPresented = false

    @State
    private var installedACPAdapterPaths: [ModelProvider: String] = [:]

    @State
    private var pendingInstallRecommendation: ACPAdapterRecommendation?

    @State
    private var isInstallingAdapter = false

    @State
    private var adapterInstallError: String?

    private var selectedProvider: ModelProvider? {
        if case .provider(let provider) = selectedItem { provider } else { nil }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("All Providers")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        Task { await refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(isRefreshing ? .tertiary : .secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                    .help("Re-scan local agent executables.")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider()

                List(selection: $selectedItem) {
                    ForEach(results) { item in
                        providerRow(item)
                            .tag(Item.provider(item.provider))
                    }
                    Section("Proxy") {
                        cliProxyRow
                            .tag(Item.cliProxy)
                    }
                }
                .listStyle(.inset)
            }
            .frame(width: 210)

            Divider()

            Group {
                if selectedItem == .cliProxy {
                    CLIProxySettingsForm(store: services.cliProxy)
                } else if let provider = selectedProvider,
                   let result = results.first(where: { $0.provider == provider }) {
                    detailForm(for: result)
                } else {
                    Text("Select a provider to inspect its launch profile.")
                        .foregroundStyle(.secondary)
                        .frame(
                            maxWidth : .infinity,
                            maxHeight: .infinity
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await refresh()
        }
        .onChange(of: selectedProvider) {
            syncDrafts()
            errorMessage = nil
            adapterInstallError = nil
        }
        .confirmationDialog(
            "Install \(pendingInstallRecommendation?.displayName ?? "ACP adapter")?",
            isPresented: Binding(
                get: { pendingInstallRecommendation != nil },
                set: { if !$0 { pendingInstallRecommendation = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Install via npm") {
                if let recommendation = pendingInstallRecommendation {
                    pendingInstallRecommendation = nil
                    Task { await installAndSwitchToACP(recommendation) }
                }
            }
            Button("Cancel", role: .cancel) {
                pendingInstallRecommendation = nil
            }
        } message: {
            Text("CoCo will run:\n\(pendingInstallRecommendation?.installCommand ?? "")")
        }
        .fileImporter(
            isPresented            : $isExecutablePickerPresented,
            allowedContentTypes    : [.unixExecutable, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                executableDraft = url.path
            }
        }
    }

    private func providerRow(_ item: ProviderDiscoveryResult) -> some View {
        let availability = ProviderAvailability(result: item)
        return row(
            title : item.provider.title,
            status: availability.title,
            color : availability.color,
            badge : ProviderAvailability.bridgeBadge(for: item.provider, bridge: item.bridge)
        )
    }

    private var cliProxyRow: some View {
        let (status, color): (String, Color) = switch services.cliProxy.state {
        case .unconfigured: ("Not configured", .secondary)
        case .disabled:     ("Off", .secondary)
        case .notTested:    ("Not tested", .secondary)
        case .checking:     ("Checking…", .secondary)
        case .connected:    ("Connected", .green)
        case .failed:       ("Not connected", .red)
        }
        return row(title: "CLIProxyAPI", status: status, color: color, badge: "Proxy")
    }

    private func row(
        title : String,
        status: String,
        color : Color,
        badge : String
    ) -> some View {
        HStack(spacing: 8) {
            statusDot(color)
            VStack(
                alignment: .leading,
                spacing  : 2
            ) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            StatusPill(title: badge)
        }
        .accessibilityElement(children: .combine)
    }

    private func detailForm(for result: ProviderDiscoveryResult) -> some View {
        Form {
            let availability = ProviderAvailability(result: result)
            Section {
                LabeledContent("State") {
                    HStack(spacing: 6) {
                        statusDot(availability.color)
                        Text(availability.title)
                    }
                }
                LabeledContent("Bridge") {
                    StatusPill(title: ProviderAvailability.bridgeBadge(for: result.provider, bridge: result.bridge))
                }
                if result.bridge != nil {
                    LabeledContent("Resolved path") {
                        Text(result.resolvedPath ?? "Not found")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(result.resolvedPath == nil ? .secondary : .primary)
                            .textSelection(.enabled)
                    }
                    LabeledContent("Sign-in") {
                        Text("Checked when a session starts")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(result.displayName)
            }

            if let recommendation = ACPAdapterRecommendation.recommendation(for: result.provider) {
                acpAdapterSection(
                    recommendation: recommendation,
                    currentBridge : profiles[result.provider]?.bridge
                )
            }

            if let loginHint = result.loginHint {
                Section("Login Command") {
                    CodeBoxView(
                        code    : loginHint,
                        language: "bash",
                        onCopy  : {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(loginHint, forType: .string)
                        }
                    )
                }
            }

            if profiles[result.provider] == nil {
                Section {
                    Text("No launch profile. CoCo cannot chat through this provider yet. You can store its API key or server address in Set Up Agents.")
                        .foregroundStyle(.secondary)
                    Button("Set Up Agents…") {
                        services.isOnboardingPresented = true
                    }
                    .controlSize(.small)
                }
            }

            if let profile = profiles[result.provider] {
                Section {
                    LabeledContent("Executable") {
                        TextField(
                            "Executable",
                            text: $executableDraft
                        )
                        .labelsHidden()
                        .font(.system(.body, design: .monospaced))

                        Button("Choose…") {
                            isExecutablePickerPresented = true
                        }
                        .controlSize(.small)
                    }

                    VStack(
                        alignment: .leading,
                        spacing  : 4
                    ) {
                        Text("Arguments (one literal argument per line)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $argumentsDraft)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(height: 64)
                            .overlay {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(.quaternary, lineWidth: 1)
                            }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    HStack(spacing: 8) {
                        Button("Save Override") {
                            Task { await saveProfile(profile) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("Reset Default") {
                            Task { await reset(provider: profile.provider) }
                        }
                        .controlSize(.small)
                    }
                } header: {
                    Text("Launch Profile")
                } footer: {
                    Text("Overrides are saved locally in Application Support and take effect on the next connection. Answers under way finish with the earlier settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func acpAdapterSection(
        recommendation: ACPAdapterRecommendation,
        currentBridge : ACPAgentProfile.BridgeKind?
    ) -> some View {
        let adapterPath = installedACPAdapterPaths[recommendation.provider]
        let isUsingACP  = currentBridge == .acp

        return Section("ACP Adapter (Recommended)") {
            Text(recommendation.summary)
                .font(.caption)
                .foregroundStyle(.secondary)

            if isUsingACP {
                HStack {
                    Label("Using native ACP bridge", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)

                    Spacer()

                    Button("Switch back to CLI") {
                        Task { await reset(provider: recommendation.provider) }
                    }
                    .controlSize(.small)
                }
            } else if adapterPath != nil {
                HStack {
                    Text("\(recommendation.executableName) is installed on this Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Switch to ACP") {
                        Task { await switchToACP(recommendation) }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            } else {
                CodeBoxView(
                    code    : recommendation.installCommand,
                    language: "bash",
                    onCopy  : {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(recommendation.installCommand, forType: .string)
                    }
                )

                HStack {
                    if isInstallingAdapter {
                        ProgressView()
                            .controlSize(.small)
                        Text("Installing via npm…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Install & Switch to ACP…") {
                            adapterInstallError = nil
                            pendingInstallRecommendation = recommendation
                        }
                        .controlSize(.small)
                    }
                    Spacer()
                }
            }

            if let adapterInstallError {
                Text(adapterInstallError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func switchToACP(_ recommendation: ACPAdapterRecommendation) async {
        try? await services.acpRegistry.setProfile(recommendation.makeACPProfile())
        adapterInstallError = nil
        await refresh()
    }

    private func installAndSwitchToACP(_ recommendation: ACPAdapterRecommendation) async {
        isInstallingAdapter = true
        adapterInstallError = nil
        defer { isInstallingAdapter = false }

        do {
            _ = try await ACPAdapterInstaller.install(recommendation)
            await switchToACP(recommendation)
        } catch {
            adapterInstallError = error.localizedDescription
        }
    }

    private func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        let current = await services.acpRegistry.allProfiles()
        profiles = current
        results  = await ProviderDiscoveryService.discover(profiles: current)
        var adapters: [ModelProvider: String] = [:]
        for (provider, recommendation) in ACPAdapterRecommendation.all {
            if let path = ACPAdapterInstaller.resolvedAdapterPath(for: recommendation) {
                adapters[provider] = path
            }
        }
        installedACPAdapterPaths = adapters
        syncDrafts()
    }

    private func syncDrafts() {
        guard let selectedProvider,
              let profile = profiles[selectedProvider] else { return }
        executableDraft = profile.executable
        argumentsDraft  = profile.arguments.joined(separator: "\n")
    }

    private func saveProfile(_ profile: ACPAgentProfile) async {
        var updated = profile
        updated.executable = executableDraft
        updated.arguments = argumentsDraft
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        do {
            try await services.acpRegistry.setProfile(updated)
            errorMessage = nil
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reset(provider: ModelProvider) async {
        await services.acpRegistry.resetProfile(for: provider)
        errorMessage = nil
        await refresh()
    }

    private func statusDot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
    }
}

#Preview("Provider Settings · Dark") {
    ProviderSettingsView(services: .makePreviewServices())
        .frame(width: 620, height: 560)
        .preferredColorScheme(.dark)
}
#endif
