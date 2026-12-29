#if os(macOS)
import SwiftUI

/// The fields under an open row of the MCP list. One takes a command or an address, the rest is
/// optional.
struct OnboardingMCPServerForm: View {

    @Binding
    var draft  : MCPServerDraft
    let problem: MCPServerDraft.Problem?
    let isWide : Bool

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 14
        ) {
            // The same two fields side by side or stacked, so a resize keeps the one being typed in.
            let layout = isWide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))

            layout {
                HStack(
                    alignment: .top,
                    spacing  : 12
                ) {
                    CoCoTextField(
                        title       : "Command or address",
                        placeholder : "npx -y @playwright/mcp  or  https://…",
                        text        : $draft.endpoint,
                        isMonospaced: true,
                        error       : error(.endpointMissing, .endpointInvalid, .unclosedQuote)
                    )

                    if draft.isRemote {
                        protocolPicker
                            .transition(.opacity)
                    }
                }

                CoCoTextField(
                    title      : "Name",
                    placeholder: draft.suggestedName.isEmpty ? "Taken from the command" : draft.suggestedName,
                    text       : $draft.name,
                    error      : nameError
                )
                .frame(maxWidth: isWide ? 260 : .infinity)
            }

            if !draft.endpoint.isEmpty {
                secretFields
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .padding(.top, 4)
        .padding(.bottom, OnboardingLayout.cardInset)
    }

    /// Lets a remote server use another protocol than the one its address suggests.
    private var protocolPicker: some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            Text("Protocol")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Picker(
                "Protocol",
                selection: Binding(
                    get: { draft.effectiveRemote },
                    set: { draft.remote = $0 }
                )
            ) {
                ForEach(MCPServerDraft.Remote.allCases) { remote in
                    Text(remote.rawValue).tag(remote)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            // As tall as the field beside it.
            .frame(height: 32)
        }
    }

    private var secretFields: some View {
        VStack(
            alignment: .leading,
            spacing  : 8
        ) {
            if draft.keepsSavedValues {
                ForEach(draft.savedValues.keys.sorted(), id: \.self) { key in
                    savedValueRow(key)
                        .transition(.opacity)
                }
            } else if let notice = draft.savedValuesNotice {
                savedValuesNotice(notice)
                    .transition(.opacity)
            }

            HStack(
                alignment: .top,
                spacing  : 12
            ) {
                CoCoTextField(
                    title       : draft.isRemote ? "Header (optional)" : "Variable (optional)",
                    placeholder : draft.secretNamePlaceholder,
                    text        : $draft.secretName,
                    isMonospaced: true,
                    error       : error(.secretNameMissing)
                )
                .frame(maxWidth: isWide ? 260 : 170)

                CoCoAPIKeyField(
                    title               : "Secret value",
                    placeholder         : draft.isRemote ? "Bearer …" : "Value",
                    key                 : $draft.secretValue,
                    error               : secretError,
                    showsKeychainCaption: false
                )
                .id(draft.original?.id)
            }

            Text("Stored only in the macOS Keychain, never in CoCo's files.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func savedValuesNotice(_ notice: String) -> some View {
        HStack(spacing: 8) {
            Label(notice, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)

            Spacer(minLength: 8)

            if draft.canKeepSavedValues {
                Button("Send Them to This One") {
                    draft.keepSavedValues()
                }
                .controlSize(.small)
            }
        }
    }

    private func savedValueRow(_ key: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "key.fill")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(key)
                .font(.caption.monospaced())
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(KeychainSecretStore.isReference(draft.savedValues[key] ?? "") ? "In Keychain" : "Saved")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            OnboardingIconButton(
                symbol: "trash",
                help  : "Remove \(key)"
            ) {
                draft.savedValues[key] = nil
            }
        }
    }

    private func error(_ problems: MCPServerDraft.Problem...) -> String? {
        problem.flatMap { problems.contains($0) ? $0.message : nil }
    }

    private var secretError: String? {
        if case .secretNotSaved = problem { problem?.message } else { nil }
    }

    private var nameError: String? {
        switch problem {
        case .nameMissing, .nameTaken: problem?.message
        default: nil
        }
    }
}
#endif
