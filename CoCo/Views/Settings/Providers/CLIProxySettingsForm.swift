#if os(macOS)
import SwiftUI

/// Sets up a server chats can go to: its address, what carries the chats, its key, and a test. Its cards go in a
/// `SettingsPane`.
struct CLIProxySettingsForm: View {

    private static let shownModels = 6

    let store: CLIProxyStore

    /// Which profile is shown; `store` is that one's.
    @Binding
    var kind: APIProfileKind

    @State
    private var addressDraft = ""

    @State
    private var keyDraft = ""

    @State
    private var isReplacingKey = false

    private var configuration: CLIProxyConfiguration { store.configuration }

    private var isAddressChanged: Bool {
        addressDraft.trimmingCharacters(in: .whitespacesAndNewlines) != configuration.baseURLString
    }

    private var addressProblem: CLIProxyEndpoint.Problem? {
        guard !addressDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do {
            _ = try CLIProxyEndpoint(addressDraft)
            return nil
        } catch {
            return error
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsRowMetrics.sectionGap) {
            serverSection
            keySection
            connectionSection
        }
        .disabled(!store.isLoaded)
        .onChange(of: configuration.baseURLString, initial: true, showAddress)
        .onChange(of: store.kind) {
            // What was typed for one server is not for the next.
            showAddress()
            endKeyEntry()
        }
    }

    private var serverSection: some View {
        SettingsSection(
            title : "API Profiles",
            footer: "Chats run in Claude Code or Codex on this Mac, and ask this server for the answers.",
            item  : .agent(store.kind.provider)
        ) {
            SettingsSegmented(title: "API profile", values: APIProfileKind.allCases, label: \.title, selection: $kind)
        } content: {
            SettingsRow(.proxyServer, detail: "Shows \(store.kind.title) in the model picker. When off, CoCo asks nothing of it.") {
                Toggle(
                    SettingsItem.proxyServer.title,
                    isOn: Binding(
                        get: { configuration.isEnabled },
                        set: { store.setEnabled($0) }
                    )
                )
            }

            SettingsRow("Runs through", detail: "Claude needs the Messages API on the server, Codex the Responses API.") {
                SettingsSegmented(
                    title    : "Runs through",
                    values   : APIRunner.allCases,
                    label    : \.title,
                    selection: Binding(
                        get: { configuration.usedRunner },
                        set: { store.setRunner($0) }
                    )
                )
            }

            HStack(alignment: .top, spacing: 10) {
                CoCoTextField(
                    title       : "Base URL",
                    placeholder : store.kind.suggestedBaseURL.isEmpty ? "https://…" : "e.g. \(store.kind.suggestedBaseURL)",
                    text        : $addressDraft,
                    isMonospaced: true,
                    error       : addressProblem?.localizedDescription
                )
                .onSubmit(saveAddress)

                Button("Save", action: saveAddress)
                    .disabled(!isAddressChanged || addressProblem != nil)
                    // Level with the box, under its title.
                    .padding(.top, 22)
            }
            .settingsBlock()

            if let saveError = store.saveError {
                SettingsNotice(error: saveError)
            }
        }
    }

    private var keySection: some View {
        SettingsSection(title: SettingsItem.proxyKey.title, item: .proxyKey) {
            if let earlier = configuration.strandedKeyOrigin {
                strandedKeyNotice(earlier)
            }

            if configuration.hasUsableKey, !isReplacingKey {
                SettingsRow("Saved in your macOS Keychain", detail: configuration.keyOrigin.map { "Sent only to \($0)" }) {
                    HStack(spacing: 8) {
                        Button("Replace…") { isReplacingKey = true }
                        Button("Remove", role: .destructive) {
                            Task { await store.removeKey() }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    CoCoAPIKeyField(
                        title               : store.kind.needsKey ? "API key" : "API key (if the server asks for one)",
                        key                 : $keyDraft,
                        showsKeychainCaption: true,
                        onSave              : saveKey
                    )
                    .disabled(configuration.endpoint == nil || isAddressChanged)

                    if configuration.endpoint == nil || isAddressChanged {
                        Text("Save the base URL first: the key is kept for that server only.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                    if isReplacingKey {
                        Button("Cancel", action: endKeyEntry)
                    }
                }
                .settingsBlock()
            }

            if let keyError = store.keyError {
                SettingsNotice(error: keyError)
            }
        }
        .disabled(store.isChangingKey)
        .onChange(of: configuration.keyOrigin, endKeyEntry)
        .onChange(of: configuration.baseURLString, endKeyEntry)
    }

    private func strandedKeyNotice(_ earlier: String) -> some View {
        SettingsNotice(
            message: "The saved key was given for \(earlier). CoCo does not send it to any other server, and chats wait. "
                + "Enter it again, or confirm that this server may have it."
        ) {
            if configuration.endpoint != nil {
                Button("Use for This Server") {
                    Task { await store.moveKeyToCurrentServer() }
                }
                .disabled(isAddressChanged)
            }
            Button("Remove Key", role: .destructive) {
                Task { await store.removeKey() }
            }
        }
    }

    private var connectionSection: some View {
        SettingsSection(title: SettingsItem.proxyConnection.title, item: .proxyConnection) {
            HStack(spacing: 9) {
                status
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("Test Connection") {
                    Task { await store.probe() }
                }
                .disabled(
                    !configuration.isEnabled || configuration.endpoint == nil || isAddressChanged
                        || store.isChangingKey || store.state == .checking
                )
            }
            .settingsBlock()

            if case .connected(let models) = store.state, !models.isEmpty {
                Text(Self.preview(of: models))
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
                    .textSelection(.enabled)
                    .settingsBlock()
            }
            if let lastTestedAt = configuration.lastTestedAt {
                SettingsRow("Last tested") {
                    Text(lastTestedAt, format: .dateTime.day().month().hour().minute())
                        .font(.system(size: 12.5).monospacedDigit())
                        .foregroundStyle(SettingsInk.quiet)
                }
            }
        }
    }

    private var status: some View {
        let (words, color): (String, Color?) = switch store.state {
        case .unconfigured:         ("No server address yet", nil)
        case .disabled:             ("Off", nil)
        case .notTested:            ("Not tested", nil)
        case .checking:             ("Checking…", nil)
        case .connected(let models): (models.count == 1 ? "Connected, 1 model" : "Connected, \(models.count) models", .green)
        case .failed(let message):  (message, .red)
        }

        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            if store.state == .checking {
                SettingsProgress(text: words)
            } else {
                SettingsStatusDot(color: color)
                Text(words)
                    .font(.system(size: 13))
                    .foregroundStyle(color == nil ? SettingsInk.quiet : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The first few names, and how many more there are.
    static func preview(of models: [CLIProxyModel]) -> String {
        let names = models.prefix(shownModels).map(\.info.title).joined(separator: ", ")
        let rest  = models.count - shownModels
        return rest > 0 ? "\(names) and \(rest) more" : names
    }

    /// A profile without an address starts from the usual one, which is only used once it is saved.
    private func showAddress() {
        let saved    = configuration.baseURLString
        addressDraft = saved.isEmpty ? store.kind.suggestedBaseURL : saved
    }

    private func saveAddress() {
        // What is wrong with it is already shown under the field.
        try? store.setBaseURL(addressDraft)
        if addressProblem == nil {
            addressDraft = configuration.baseURLString
        }
    }

    private func saveKey() {
        Task {
            if await store.saveKey(keyDraft) { endKeyEntry() }
        }
    }

    private func endKeyEntry() {
        keyDraft       = ""
        isReplacingKey = false
    }
}

#Preview("API Profiles · Dark") {
    @Previewable @State var kind = APIProfileKind.cliProxy
    @Previewable @State var services = AppServices.makePreviewServices()

    SettingsPane {
        if let store = services.apiProfiles.first(where: { $0.kind == kind }) {
            CLIProxySettingsForm(store: store, kind: $kind)
        }
    }
    .frame(width: 640, height: 640)
        .preferredColorScheme(.dark)
}
#endif
