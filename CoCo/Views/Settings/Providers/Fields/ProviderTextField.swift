#if os(macOS)
import SwiftUI

/// A line to type a path or an address in.
struct ProviderTextField<Accessory: View>: View {

    let title      : String
    let symbol     : String
    let placeholder: String

    @Binding
    var text: String

    var error: String?

    @ViewBuilder
    var accessory: Accessory

    @FocusState
    private var isFocused: Bool

    var body: some View {
        ProviderField(title: title, symbol: symbol, error: error, isFocused: $isFocused) {
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .autocorrectionDisabled()
                .focused($isFocused)
                .accessibilityLabel(title)
        } accessory: {
            accessory
        }
    }
}
#endif
