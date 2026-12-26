#if os(macOS)
import SwiftUI

/// The composer's own menu of permissions, and what the mode chosen in it lets an agent do.
struct PermissionPreview: View {

    private enum Answer {
        case free, asks, never

        var title: String {
            switch self {
            case .free:  "Goes ahead"
            case .asks:  "Asks you first"
            case .never: "Waits for your approval"
            }
        }

        var symbolName: String {
            switch self {
            case .free:  "checkmark.circle.fill"
            case .asks:  "hand.raised.fill"
            case .never: "pause.circle.fill"
            }
        }
    }

    private static let modes = PermissionModes.claude
    private static let acts  = [
        (title: "Read the project", symbolName: "doc.text"),
        (title: "Edit a file", symbolName: "pencil.line"),
        (title: "Run a command", symbolName: "terminal"),
    ]

    @State
    private var chosen = "acceptEdits"

    @State
    private var isOpen = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// As the modes say of themselves, in the order of `acts`.
    private var answers: [Answer] {
        switch chosen {
        case "acceptEdits": [.free, .free, .asks]
        case "plan":        [.free, .never, .never]
        default:            [.free, .asks, .asks]
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Text("Permissions")
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 8)
                ComposerPermissionMenu(modes: Self.modes, chosen: chosen, isEnabled: true, isOpen: $isOpen)
                    .background(Color.primary.opacity(0.06), in: ComposerBox.controlShape)
                    .overlay(alignment: .topTrailing) {
                        if isOpen { list }
                    }
            }
            // The list opens over what is under it.
            .zIndex(1)

            VStack(spacing: 0) {
                ForEach(Self.acts.indices, id: \.self) { index in
                    let answer = answers[index]
                    if index > 0 { Divider() }
                    HStack(spacing: 10) {
                        Image(systemName: Self.acts[index].symbolName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(SettingsInk.quiet)
                            .frame(width: 18)
                        Text(Self.acts[index].title)
                            .font(.system(size: 13))
                        Spacer(minLength: 8)
                        Text(answer.title)
                            .font(.system(size: 12.5))
                            .foregroundStyle(SettingsInk.quiet)
                            .contentTransition(.opacity)
                        Image(systemName: answer.symbolName)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(color(of: answer))
                            .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                            .frame(width: 18)
                    }
                    .frame(height: 46)
                    .accessibilityElement(children: .combine)
                }
            }
            .animation(reducesMotion ? .linear(duration: 0.15) : .snappy(duration: 0.3), value: chosen)
        }
        .frame(maxHeight: .infinity)
    }

    /// The composer's own list, under the button: there is no composer here for it to rise from.
    private var list: some View {
        let drop = ComposerBox.controlHeight + 6

        return ComposerPermissionPopover(
            modes    : Self.modes,
            chosen   : chosen,
            maxWidth : ComposerPermissionPopover.width,
            maxHeight: 240,
            onChoose : { chosen = $0 },
            onClose  : { isOpen = false }
        )
        .liquidGlassSurface(in: CoCoRadii.shape(ComposerBox.cornerRadius), tint: ComposerBox.glassTint(theme))
        .background {
            // The button too is inside: it closes the list itself.
            OutsideDismissal(isActive: true) { isOpen = false }
                .padding(.top, -drop)
        }
        .fixedSize()
        .offset(y: drop)
        .transition(.opacity)
    }

    private func color(of answer: Answer) -> Color {
        switch answer {
        case .free:  UpdateInk.accent(in: colorScheme, on: theme)
        case .asks:  UpdateInk.amber(in: colorScheme)
        case .never: SettingsInk.quiet
        }
    }
}
#endif
