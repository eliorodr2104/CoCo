#if os(macOS)
import SwiftUI

/// Rectangular single-line input for keys and endpoints: an accent ring while focused, and the
/// problem spelled out underneath when the value cannot be used.
struct OnboardingField: View {

    let title      : String
    let placeholder: String
    @Binding
    var text       : String
    var isSecure   : Bool = false
    var error      : String?
    /// Ready to type into as soon as it is on screen.
    var focusesOnAppear = false

    @FocusState
    private var isFocused: Bool

    private var borderColor: Color {
        if isFocused { return .accentColor }
        return error == nil ? Color.primary.opacity(0.16) : .red
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, design: .monospaced))
            .focused($isFocused)
            .onAppear {
                if focusesOnAppear {
                    isFocused = true
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                Color.primary.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isFocused ? 2 : 1)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isFocused = true
            }
            .accessibilityLabel(title)

            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}
#endif
