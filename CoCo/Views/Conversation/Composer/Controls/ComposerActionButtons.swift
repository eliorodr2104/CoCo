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

    private var primaryButtonFace: some View {
        let iconStyle: AnyShapeStyle = isActiveAppearance
            ? AnyShapeStyle(.primary)
            : AnyShapeStyle(.tertiary)
        let boxStyle: AnyShapeStyle = isActiveAppearance
            ? AnyShapeStyle(.secondary.opacity(0.36))
            : AnyShapeStyle(.tertiary.opacity(0.16))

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
