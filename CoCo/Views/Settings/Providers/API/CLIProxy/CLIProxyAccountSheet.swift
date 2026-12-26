#if os(macOS)
import SwiftUI

/// Where an account of the pool is written in: its name, its server and its key.
struct CLIProxyAccountSheet: View {

    private static let width: CGFloat = 440

    let store: CLIProxyStore

    private let isNew: Bool

    /// Of the one being changed, or the one there will be: a second try does not add another.
    @State
    private var id: String

    @State
    private var name: String

    @State
    private var draft: APIProfileDraft

    @State
    private var key = ""

    @State
    private var isSaving = false

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.cocoTheme)
    private var theme

    init(
        store  : CLIProxyStore,
        account: CLIProxyAccount?
    ) {
        var draft = APIProfileDraft()
        draft.address = account?.baseURLString ?? ""

        self.store = store
        isNew      = account == nil
        _id        = State(initialValue: account?.id ?? UUID().uuidString)
        _name      = State(initialValue: account?.label ?? "")
        _draft     = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(isNew ? "Add Account" : "Edit Account")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 14) {
                ProviderTextField(title: "Name", symbol: "tag", placeholder: "Work", text: $name) { EmptyView() }
                ProviderTextField(
                    title      : "Base URL",
                    symbol     : "link",
                    placeholder: "https://…",
                    text       : $draft.address,
                    error      : draft.problem?.localizedDescription
                ) {
                    EmptyView()
                }
                ProviderKeyField(key: $key, prompt: prompt)
            }

            if let error = store.accountError {
                ProviderErrorText(message: error)
            }

            HStack(spacing: 8) {
                Label("Only for this server", systemImage: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .help("The key is kept in your macOS Keychain, and sent only to this server")
                Spacer(minLength: 8)
                Button("Cancel") { dismiss() }
                    .buttonStyle(.settings)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.cancelAction)
                ProviderActionButton(title: isNew ? "Add" : "Save", symbol: isNew ? "plus" : "checkmark", isBusy: isSaving, action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.endpoint == nil)
            }
        }
        .padding(22)
        .frame(width: Self.width)
        .background(Color(theme.surfaceColorName))
        .onAppear { store.forgetAccountError() }
    }

    /// What the empty field stands for. A key that is saved goes on only with the server it was given for.
    private var prompt: String {
        guard let saved = store.configuration.effectiveAccounts.first(where: { $0.id == id })?.keyOrigin else {
            return "Paste its API key"
        }
        return saved == draft.endpoint?.origin ? "Saved. Paste another to replace it" : "This address needs a key of its own"
    }

    private func save() {
        isSaving = true
        Task {
            // What is wrong with the address is already shown under the field.
            if (try? await store.saveAccount(id: id, label: name, baseURLString: draft.address, key: key)) == true { dismiss() }
            isSaving = false
        }
    }
}

#Preview("Account · Dark") {
    CLIProxyAccountSheet(store: CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)), account: nil)
        .preferredColorScheme(.dark)
}
#endif
