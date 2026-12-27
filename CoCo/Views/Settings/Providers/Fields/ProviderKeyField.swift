#if os(macOS)
import SwiftUI

/// A key to paste, hidden unless the eye shows it. It is only handed over: who has it saves it and empties the field.
struct ProviderKeyField: View {

    @Binding
    var key: String

    var title  = "API key"
    var prompt = "Paste your API key"
    /// Off under a heading that already names the key.
    var showsTitle = true
    /// Whose key it is. Once it is another's, nobody is typing in it any more, and it is hidden again.
    var owner: APIProfileKind?
    /// Nil where the key is saved together with what is around the field.
    var onSave: (() -> Void)?

    @State
    private var isRevealed = false

    @FocusState
    private var isFocused: Bool

    private var isEmpty: Bool {
        key.allSatisfy(\.isWhitespace)
    }

    var body: some View {
        ProviderField(title: title, symbol: "key", showsTitle: showsTitle, isFocused: $isFocused) {
            Group {
                if isRevealed {
                    TextField(prompt, text: $key)
                } else {
                    SecureField(prompt, text: $key)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, design: .monospaced))
            .autocorrectionDisabled()
            .focused($isFocused)
            .onSubmit(save)
            .accessibilityLabel(title)
        } accessory: {
            ProviderIconButton(
                title : isRevealed ? "Hide Key" : "Show Key",
                symbol: isRevealed ? "eye.slash" : "eye",
                look  : .inset,
                action: toggle
            )
            if onSave != nil {
                ProviderIconButton(title: "Save Key in Keychain", symbol: "checkmark", look: .prominent, action: save)
                    .disabled(isEmpty)
            }
        }
        .onChange(of: owner) {
            isFocused  = false
            isRevealed = false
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
        guard !isEmpty, let onSave else { return }

        isRevealed = false
        onSave()
    }
}
#endif
