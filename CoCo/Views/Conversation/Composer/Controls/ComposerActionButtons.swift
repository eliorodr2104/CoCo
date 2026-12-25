#if os(macOS)
import SwiftUI

/// ComposerActionButtons renders the trailing controls of `ComposerBar`: optional Release,
/// optional Steer, the Send/Stop circle, and the hidden Command-Return queue shortcut.
struct ComposerActionButtons: View {

    let recipient  : String
    let isAnswering: Bool
    let canSend    : Bool
    let canQueue   : Bool
    let canSteer   : Bool
    let onSend     : () -> Void
    let onStop     : () -> Void
    let onRelease  : (() -> Void)?
    let onSteer    : (() -> Void)?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.stopShortcut)
    private var stopShortcut

    @State
    private var isActiveAppearance: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if let onRelease {
                releaseButton(onRelease)
                    .transition(
                        .scale(
                            scale : 0.3,
                            anchor: .trailing
                        )
                        .combined(with: .opacity)
                    )
            }

            if let onSteer, canSteer {
                SteerButton(
                    recipient: recipient,
                    action   : onSteer
                )
            }

            primaryButton
                .background {
                    queueShortcut
                }
        }
        .animation(
            reducesMotion ? nil : .spring(
                duration: 0.35,
                bounce  : 0.15
            ),
            value: onRelease != nil
        )
    }

    @ViewBuilder
    private var queueShortcut: some View {
        if canQueue {
            Button(
                "Queue Message",
                action: onSend
            )
            .keyboardShortcut(
                .return,
                modifiers: .command
            )
            .buttonStyle(.plain)
            .focusable(false)
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    private func releaseButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: ComposerBar.releaseSymbol)
                .font(
                    .system(
                        size  : 13,
                        weight: .medium
                    )
                )
                .foregroundStyle(.primary)
                .frame(
                    width : ComposerBar.releaseSide,
                    height: ComposerBar.releaseSide
                )
                .background(
                    Color.primary.opacity(0.06),
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("End the current session.")
        .accessibilityLabel("Release Session")
    }

    private var primaryButton: some View {
        let isEnabled = isAnswering || canSend
        let shortcut  = isAnswering
            ? stopShortcut
            : KeyboardShortcut(
                .return,
                modifiers: .command
            )

        return Button(action: isAnswering ? onStop : onSend) {
            primaryButtonFace
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .keyboardShortcut(shortcut)
        .help(isAnswering ? "Stop response." : "Send message.")
        .accessibilityLabel(isAnswering ? "Stop response from \(recipient)" : "Send Message")
        .onAppear {
            isActiveAppearance = isEnabled
        }
        .onChange(of: isEnabled) { _, newValue in
            withAnimation(
                reducesMotion ? nil : .easeInOut(duration: 0.2)
            ) {
                isActiveAppearance = newValue
            }
        }
    }

    /// The accent says the message can go. Stopping is always possible, so it stays neutral, and an
    /// inactive window turns the accent gray like the system's own controls.
    private var primaryButtonFace: some View {
        let isAccented = isActiveAppearance && !isAnswering && appearsActive
        let iconStyle: AnyShapeStyle = if isAccented {
            AnyShapeStyle(theme.accentLabelColor(in: colorScheme, isActive: true))
        } else {
            isActiveAppearance
                ? AnyShapeStyle(.primary)
                : AnyShapeStyle(Color.primary.opacity(colorScheme == .dark ? 0.6 : 0.88))
        }
        let boxStyle: AnyShapeStyle = if isAccented {
            AnyShapeStyle(Color(theme.accentColorName))
        } else {
            // The system halves both of a disabled button, so it still ends up fainter than one that can be pressed.
            AnyShapeStyle(Color.primary.opacity(isActiveAppearance ? 0.2 : 0.3))
        }

        return Image(systemName: isAnswering ? "stop.fill" : "arrow.up")
            .font(
                .system(
                    size  : isAnswering ? 10 : 12,
                    weight: .semibold
                )
            )
            .foregroundStyle(iconStyle)
            .frame(
                width : ComposerBar.circleSide,
                height: ComposerBar.circleSide
            )
            .background(
                boxStyle,
                in: Circle()
            )
            .contentShape(Circle())
    }
}
#endif
