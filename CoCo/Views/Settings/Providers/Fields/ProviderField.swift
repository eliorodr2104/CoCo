#if os(macOS)
import SwiftUI

/// The box of an input: its name above, a symbol before what is typed, its own buttons after it, and what is wrong with
/// it underneath.
struct ProviderField<Input: View, Accessory: View>: View {

    static var height: CGFloat { 38 }

    let title    : String
    let symbol   : String
    var error    : String?
    /// Off where the name is already right above the box. VoiceOver reads it either way.
    var showsTitle = true
    let isFocused: FocusState<Bool>.Binding

    @ViewBuilder
    var input: Input

    @ViewBuilder
    var accessory: Accessory

    @State
    private var isHovered = false

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.control)

        VStack(alignment: .leading, spacing: 8) {
            if showsTitle {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SettingsInk.quiet)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .top, spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isFocused.wrappedValue ? Color(theme.accentColorName) : SettingsInk.quiet)
                    .frame(width: 16, height: Self.height)
                    .accessibilityHidden(true)
                input
                    .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading)
                HStack(spacing: 2) { accessory }
                    .frame(height: Self.height)
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            // Behind the input, for a click beside the words to start typing too.
            .background {
                shape
                    .fill(Color.primary.opacity(isHovered && isEnabled ? SettingsInk.hover : SettingsInk.field))
                    .onTapGesture { isFocused.wrappedValue = true }
            }
            .overlay {
                shape
                    .strokeBorder(rim, lineWidth: isFocused.wrappedValue ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .background {
                shape
                    .inset(by: -3)
                    .stroke(Color(theme.accentColorName).opacity(isFocused.wrappedValue && error == nil ? 0.2 : 0), lineWidth: 3)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { isHovered = $0 }

            if let error {
                ProviderErrorText(message: error)
                    .transition(.opacity)
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.15), value: isFocused.wrappedValue)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .animation(reducesMotion ? nil : .smooth(duration: 0.2), value: error)
    }

    private var rim: Color {
        if error != nil { return .red }

        return isFocused.wrappedValue ? Color(theme.accentColorName) : .primary.opacity(0.14)
    }
}
#endif
