#if os(macOS)
import SwiftUI

/// Shared chrome for CoCo's single-line inputs: a label above, a supercircle box with a focus
/// ring, and the problem spelled out underneath when the value cannot be used.
struct CoCoFieldChrome: ViewModifier {

    let title          : String
    let error          : String?
    var trailingPadding: CGFloat = 10
    let isFocused      : FocusState<Bool>.Binding

    @Environment(\.cocoTheme)
    private var theme

    private var borderColor: Color {
        if error != nil { return .red }
        return isFocused.wrappedValue ? Color(theme.accentColorName) : Color.primary.opacity(0.16)
    }

    func body(content: Content) -> some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            content
                .padding(.leading, 10)
                .padding(.trailing, trailingPadding)
                .frame(height: 32)
                .background(
                    Color.primary.opacity(0.05),
                    in: CoCoRadii.shape(CoCoRadii.control)
                )
                .overlay {
                    CoCoRadii.shape(CoCoRadii.control)
                        .strokeBorder(borderColor, lineWidth: isFocused.wrappedValue ? 2 : 1)
                        .allowsHitTesting(false)
                }
                .contentShape(CoCoRadii.shape(CoCoRadii.control))
                .onTapGesture {
                    isFocused.wrappedValue = true
                }

            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeOut(duration: 0.12), value: isFocused.wrappedValue)
    }
}
#endif
