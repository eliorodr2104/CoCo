#if os(macOS)
import SwiftUI

/// The sheet a server is written in: its fields, where secrets go, what is wrong, and the way out.
struct MCPServerSheet<Fields: View>: View {

    let title    : String
    let doneTitle: String
    let error    : String?
    /// True once it is saved, and the sheet can go.
    let onDone   : () async -> Bool

    @ViewBuilder
    let fields: Fields

    @State
    private var isSaving = false

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    fields
                    Text("Give tokens as environment variables or headers, which are stored in the Keychain: arguments are saved as they are.")
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsInk.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 420)
            .fixedSize(horizontal: false, vertical: true)

            if let error {
                ProviderErrorText(message: error)
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(doneTitle, action: finish)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isSaving)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Color(theme.groundColorName))
        .buttonStyle(.settings)
    }

    private func finish() {
        isSaving = true
        Task {
            if await onDone() { dismiss() }
            isSaving = false
        }
    }
}
#endif
