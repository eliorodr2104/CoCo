#if os(macOS)
import SwiftUI

/// Sets up the person's CLIProxyAPI server: its address, its key, and a test of both.
struct CLIProxySettingsForm: View {

    private static let shownModels = 6

    let store: CLIProxyStore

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
        Form {
            serverSection
            keySection
            connectionSection
        }
        .formStyle(.grouped)
        .disabled(!store.isLoaded)
        .onChange(of: configuration.baseURLString, initial: true) {
            addressDraft = configuration.baseURLString
        }
    }

    private var serverSection: some View {
        Section {
            Toggle(
                "Enable CLIProxyAPI",
                isOn: Binding(
                    get: { configuration.isEnabled },
                    set: { store.setEnabled($0) }
                )
            )

            LabeledContent("Base URL") {
                // In a stack of their own, or a long address sends the button to the next line.
                HStack {
                    TextField("Base URL", text: $addressDraft, prompt: Text("e.g. \(CLIProxyConfiguration.suggestedBaseURL)"))
                        .labelsHidden()
                        .font(.system(.body, design: .monospaced))
                        .autocorrectionDisabled()
                        .onSubmit(saveAddress)

                    Button("Save", action: saveAddress)
                        .controlSize(.small)
                        .disabled(!isAddressChanged || addressProblem != nil)
                }
            }

            if let addressProblem {
                errorText(addressProblem.localizedDescription)
            }
            if let saveError = store.saveError {
                errorText(saveError)
            }
        } header: {
            Text("CLIProxyAPI")
        } footer: {
            Text(
                "Connects CoCo to a CLIProxyAPI server you run yourself. CoCo can list its models; chats do not go "
                    + "through it yet. Plain http:// works only on this Mac."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var keySection: some View {
        Section("API Key") {
            if let earlier = configuration.strandedKeyOrigin {
                strandedKeyNotice(earlier)
            }

            if configuration.hasUsableKey, !isReplacingKey {
                LabeledContent {
                    Button("Replace…") { isReplacingKey = true }
                    Button("Remove", role: .destructive) {
                        Task { await store.removeKey() }
                    }
                } label: {
                    Label("Saved in your macOS Keychain", systemImage: "lock.fill")
                }
                .controlSize(.small)
            } else {
                CoCoAPIKeyField(
                    title               : "API key (if the server asks for one)",
                    key                 : $keyDraft,
                    showsKeychainCaption: true,
                    onSave              : saveKey
                )
                .disabled(configuration.endpoint == nil || isAddressChanged)

                if configuration.endpoint == nil || isAddressChanged {
                    Text("Save the base URL first: the key is kept for that server only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if isReplacingKey {
                    Button("Cancel", action: endKeyEntry)
                        .controlSize(.small)
                }
            }

            if let keyError = store.keyError {
                errorText(keyError)
            }
        }
        .disabled(store.isChangingKey)
        .onChange(of: configuration.keyOrigin, endKeyEntry)
        .onChange(of: configuration.baseURLString, endKeyEntry)
    }

    @ViewBuilder
    private func strandedKeyNotice(_ earlier: String) -> some View {
        Label {
            Text(
                "The saved key was given for \(earlier). CoCo does not send it to any other server. "
                    + "Enter it again, or confirm that this server may have it."
            )
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        .font(.callout)

        HStack {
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
        .controlSize(.small)
    }

    private var connectionSection: some View {
        Section("Connection") {
            LabeledContent {
                Button("Test Connection") {
                    Task { await store.probe() }
                }
                .controlSize(.small)
                .disabled(
                    !configuration.isEnabled || configuration.endpoint == nil || isAddressChanged
                        || store.isChangingKey || store.state == .checking
                )
            } label: {
                status
            }

            if case .connected(let models) = store.state, !models.isEmpty {
                Text(Self.preview(of: models))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if let lastTestedAt = configuration.lastTestedAt {
                LabeledContent("Last tested") {
                    Text(lastTestedAt, format: .dateTime.day().month().hour().minute())
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch store.state {
        case .unconfigured: Text("No server address yet").foregroundStyle(.secondary)
        case .disabled:     Text("Off").foregroundStyle(.secondary)
        case .notTested:    Text("Not tested").foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Checking…")
            }
        case .connected(let models):
            Label(
                models.count == 1 ? "Connected, 1 model" : "Connected, \(models.count) models",
                systemImage: "checkmark.circle.fill"
            )
            .foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    /// The first few names, and how many more there are.
    static func preview(of models: [CLIProxyModel]) -> String {
        let names = models.prefix(shownModels).map(\.info.title).joined(separator: ", ")
        let rest  = models.count - shownModels
        return rest > 0 ? "\(names) and \(rest) more" : names
    }

    private func errorText(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.red)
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

#Preview("CLIProxyAPI · Dark") {
    CLIProxySettingsForm(store: AppServices.makePreviewServices().cliProxy)
        .frame(width: 480, height: 520)
        .preferredColorScheme(.dark)
}
#endif
