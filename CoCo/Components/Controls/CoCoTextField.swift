#if os(macOS)
import SwiftUI

/// Labelled supercircle text field for names, commands and endpoints.
struct CoCoTextField: View {

    let title       : String
    let placeholder : String
    @Binding
    var text        : String
    var isMonospaced: Bool = false
    var error       : String?

    @FocusState
    private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, design: isMonospaced ? .monospaced : .default))
            .autocorrectionDisabled(isMonospaced)
            .focused($isFocused)
            .accessibilityLabel(title)
            .modifier(
                CoCoFieldChrome(
                    title    : title,
                    error    : error,
                    isFocused: $isFocused
                )
            )
    }
}

#Preview("CoCo Text Field · Dark") {
    @Previewable @State var endpoint = "http://localhost:11434"
    VStack(spacing: 14) {
        CoCoTextField(title: "Name", placeholder: "My server", text: .constant(""))
        CoCoTextField(title: "Endpoint", placeholder: "http://…", text: $endpoint, isMonospaced: true)
        CoCoTextField(title: "Command", placeholder: "npx …", text: .constant("nope"), isMonospaced: true, error: "Command not found.")
    }
    .padding()
    .frame(width: 340)
    .preferredColorScheme(.dark)
}

#Preview("CoCo Text Field · Light") {
    @Previewable @State var endpoint = "http://localhost:11434"
    VStack(spacing: 14) {
        CoCoTextField(title: "Name", placeholder: "My server", text: .constant(""))
        CoCoTextField(title: "Endpoint", placeholder: "http://…", text: $endpoint, isMonospaced: true)
        CoCoTextField(title: "Command", placeholder: "npx …", text: .constant("nope"), isMonospaced: true, error: "Command not found.")
    }
    .padding()
    .frame(width: 340)
    .preferredColorScheme(.light)
}
#endif
