#if os(macOS)
import SwiftUI

/// Compact inline notice banner shown at the top of the conversation pane for persistence
/// recovery, save failures, or missing workspace folders (`COCO-011` / `COCO-012`).
struct ShellStatusBanner: View {

    enum Tone {
        case warning
        case error

        var color: Color {
            switch self {
            case .warning: .orange
            case .error:   .red
            }
        }

        var symbolName: String {
            switch self {
            case .warning: "exclamationmark.triangle.fill"
            case .error:   "xmark.octagon.fill"
            }
        }
    }

    @Environment(\.cocoTheme)
    private var theme

    let tone         : Tone
    let title        : String
    let message      : String
    var actionTitle  : String? = nil
    var onAction     : (() -> Void)? = nil
    var onDismiss    : (() -> Void)? = nil

    var body: some View {
        HStack(
            alignment: .center,
            spacing  : 10
        ) {
            Image(systemName: tone.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tone.color)

            VStack(
                alignment: .leading,
                spacing  : 1
            ) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }

            if let onDismiss {
                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Color(theme.surfaceColorName),
            in: CoCoRadii.shape(CoCoRadii.codeBox)
        )
        .overlay {
            CoCoRadii.shape(CoCoRadii.codeBox)
                .strokeBorder(tone.color.opacity(0.35), lineWidth: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }
}

#Preview("Shell Status Banner · Dark") {
    VStack(spacing: 8) {
        ShellStatusBanner(
            tone       : .warning,
            title      : "Project folder missing",
            message    : "Could not find /Users/developer/Projects/OldApp.",
            actionTitle: "Locate…",
            onAction   : {},
            onDismiss  : {}
        )
        ShellStatusBanner(
            tone     : .error,
            title    : "Could not save conversations",
            message  : "Disk full or permission denied.",
            onDismiss: {}
        )
    }
    .padding()
    .frame(width: 560)
    .preferredColorScheme(.dark)
}

#Preview("Shell Status Banner · Light") {
    ShellStatusBanner(
        tone       : .warning,
        title      : "History file recovered",
        message    : "The previous conversations file was unreadable and backed up safely.",
        actionTitle: "OK",
        onAction   : {}
    )
    .padding()
    .frame(width: 560)
    .preferredColorScheme(.light)
}
#endif
