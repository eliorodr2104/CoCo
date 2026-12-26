#if os(macOS)
import SwiftUI

/// The number of a step in a circle, or what became of it.
struct ProviderStepMarker: View {

    static let side: CGFloat = 20

    let number: Int
    let state : ProviderStep.State

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var color: Color? {
        switch state {
        case .done:      .green
        case .current:   Color(theme.accentColorName)
        case .attention: .orange
        case .failed:    .red
        case .upcoming:  nil
        }
    }

    private var symbol: String? {
        switch state {
        case .done:               "checkmark"
        case .attention, .failed: "exclamationmark"
        case .current, .upcoming: nil
        }
    }

    var body: some View {
        let ink = color.map { SettingsInk.word($0, in: colorScheme, on: theme) }

        ZStack {
            Circle()
                .fill((color ?? .clear).opacity(0.14))
                .strokeBorder(ink ?? Color.primary.opacity(0.3), lineWidth: state == .current ? 1.5 : 1)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
                    .id(symbol)
                    .transition(reducesMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
            } else {
                Text(number, format: .number)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .transition(.opacity)
            }
        }
        .foregroundStyle(ink ?? SettingsInk.quiet)
        .frame(width: Self.side, height: Self.side)
        .animation(reducesMotion ? nil : .snappy(duration: 0.28), value: state)
        .accessibilityHidden(true)
    }
}
#endif
