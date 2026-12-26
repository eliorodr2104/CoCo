#if os(macOS)
import SwiftUI

/// A round button with a symbol, told in words by its tooltip and to VoiceOver. A new `symbol` morphs out of the old one,
/// and it turns while what it asked for is under way.
struct ProviderIconButton: View {

    enum Look: Sendable {
        /// On a ground of its own, beside what it is about.
        case standing
        /// Inside a field, with a ground only under the pointer.
        case inset
        /// For the one that finishes something.
        case prominent
        case destructive
    }

    static let side: CGFloat = 28

    let title : String
    let symbol: String
    var look   = Look.standing
    var isBusy = false
    /// The symbol itself goes round while it is busy, where others give way to the system's spinner.
    var turns  = false
    let action: () -> Void

    @State
    private var isHovered = false

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let isLit  = isHovered && isEnabled && !isBusy
        let isAway = isBusy && !(turns && !reducesMotion)

        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                .foregroundStyle(ink)
                .modifier(ProviderTurn(isBusy: isBusy && turns))
                .opacity(isAway ? 0 : isEnabled ? 1 : 0.4)
                .overlay {
                    if isAway {
                        ProgressView()
                            .controlSize(.mini)
                            .transition(.opacity)
                    }
                }
                .frame(width: Self.side, height: Self.side)
                .background(ground(isLit: isLit), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(SteadyButtonStyle())
        .contentShape(.focusEffect, Circle())
        .disabled(isBusy)
        .onHover { isHovered = $0 }
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: symbol)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.18), value: isBusy)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: isLit)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(isBusy ? "In progress" : "")
    }

    private var accent: Color { Color(theme.accentColorName) }

    private var ink: Color {
        switch look {
        case .standing:    .primary
        case .inset:       SettingsInk.quiet
        case .prominent:   isEnabled ? SettingsInk.word(accent, in: colorScheme, on: theme) : SettingsInk.quiet
        case .destructive: SettingsInk.word(.red, in: colorScheme, on: theme)
        }
    }

    private func ground(isLit: Bool) -> Color {
        switch look {
        case .standing:    .primary.opacity(isLit ? 0.13 : SettingsInk.track)
        case .inset:       .primary.opacity(isLit ? SettingsInk.hover : 0)
        case .prominent:   isEnabled ? accent.opacity(isLit ? 0.28 : 0.16) : .clear
        case .destructive: isLit ? .red.opacity(0.16) : .primary.opacity(SettingsInk.track)
        }
    }
}

#Preview("Icon buttons · Dark") {
    HStack(spacing: 10) {
        ProviderIconButton(title: "Edit", symbol: "pencil") {}
        ProviderIconButton(title: "Done", symbol: "checkmark", look: .prominent) {}
        ProviderIconButton(title: "Choose", symbol: "folder", look: .inset) {}
        ProviderIconButton(title: "Remove", symbol: "trash", look: .destructive) {}
        ProviderIconButton(title: "Test", symbol: "antenna.radiowaves.left.and.right", isBusy: true) {}
        ProviderIconButton(title: "Save", symbol: "checkmark", look: .prominent) {}
            .disabled(true)
    }
    .padding(24)
    .preferredColorScheme(.dark)
}
#endif
