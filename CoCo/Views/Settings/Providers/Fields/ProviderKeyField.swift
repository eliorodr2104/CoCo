#if os(macOS)
import SwiftUI

/// A key to paste, hidden unless the eye shows it. It is only handed over: who has it saves it and empties the field.
struct ProviderKeyField: View {

    @Binding
    var key: String

    let onSave: () -> Void

    @State
    private var isRevealed = false

    @FocusState
    private var isFocused: Bool

    private var isEmpty: Bool {
        key.allSatisfy(\.isWhitespace)
    }

    var body: some View {
        ProviderField(title: "API key", symbol: "key", isFocused: $isFocused) {
            Group {
                if isRevealed {
                    TextField("Paste your API key", text: $key)
                } else {
                    SecureField("Paste your API key", text: $key)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, design: .monospaced))
            .autocorrectionDisabled()
            .focused($isFocused)
            .onSubmit(save)
            .accessibilityLabel("API key")
        } accessory: {
            ProviderIconButton(
                title : isRevealed ? "Hide Key" : "Show Key",
                symbol: isRevealed ? "eye.slash" : "eye",
                look  : .inset,
                action: toggle
            )
            ProviderIconButton(title: "Save Key in Keychain", symbol: "checkmark", look: .prominent, action: save)
                .disabled(isEmpty)
        }
        // The next one typed starts hidden.
        .onChange(of: key.isEmpty) { _, isEmpty in
            if isEmpty { isRevealed = false }
        }
    }

    private func toggle() {
        let wasFocused = isFocused
        isRevealed.toggle()
        guard wasFocused else { return }

        // The field that takes its place is there only after this update.
        Task { isFocused = true }
    }

    private func save() {
        guard !isEmpty else { return }

        isRevealed = false
        onSave()
    }
}
#endif
