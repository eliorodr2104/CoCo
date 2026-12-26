#if os(macOS)
import SwiftUI

/// A server and key of the pool in one line: how it stands, its name, and what can be done with it.
struct CLIProxyAccountRow: View {

    static let height: CGFloat = 36

    let account : CLIProxyAccount
    /// The last one that is on stays so: chats would have nowhere to go.
    let canTurn : Bool
    let onToggle: (Bool) -> Void
    let onEdit  : () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            SettingsStatusDot(color: color)
                .frame(width: 16)
            Text(account.label)
                .font(.system(size: 12.5))
                .lineLimit(1)
                .truncationMode(.middle)
                .opacity(account.isEnabled ? 1 : 0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .help("\(account.baseURLString)\n\(words)")
                .accessibilityValue(words)

            // The primary one is the server above.
            if account.id != CLIProxyAccount.primaryID {
                HStack(spacing: 2) {
                    ProviderIconButton(title: "Edit \(account.label)…", symbol: "pencil", look: .inset, action: onEdit)
                    ProviderIconButton(title: "Remove \(account.label)…", symbol: "trash", look: .inset, action: onRemove)
                }
            }
            Toggle("\(account.label) enabled", isOn: Binding(get: { account.isEnabled }, set: onToggle))
                .labelsHidden()
                .toggleStyle(.settings)
                .disabled(!canTurn)
                .help(canTurn ? (account.isEnabled ? "Chats can use it" : "Chats leave it out") : "At least one account stays on")
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
    }

    private var words: String {
        if !account.isEnabled { return "Off" }
        if account.strandedKeyOrigin != nil { return "Its key was saved for another server" }
        return account.hasUsableKey ? "Key in your Keychain" : "No key saved"
    }

    private var color: Color? {
        if !account.isEnabled { return nil }
        if account.strandedKeyOrigin != nil { return .orange }
        return account.hasUsableKey ? .green : nil
    }
}
#endif
