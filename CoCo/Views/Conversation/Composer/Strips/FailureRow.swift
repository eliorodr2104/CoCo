#if os(macOS)
import SwiftUI

/// One step that failed, as the next message carries it: what it was, how it ended and why, and what is asked
/// about it. A click opens the card where that is written. Only proposed, it has the button that puts it in the
/// message, and becomes that in its place.
struct FailureRow: View {

    static let height: CGFloat = 58

    let failure : MessageQuote
    let flight  : PieceFlight?
    /// Puts it in the message, when it is only proposed.
    let onAsk   : (() -> Void)?
    let onEdit  : (CGRect) -> Void
    let onReveal: () -> Void
    let onRemove: () -> Void

    @State
    private var frame: CGRect = .zero

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var details: (title: String, exitCode: Int?) {
        if case .failure(let title, let exitCode) = failure.kind { (title, exitCode) } else { (failure.excerpt, nil) }
    }

    private var reason: String? {
        ToolFailure(exitCode: nil, output: failure.text).reason
    }

    /// Its words come when the picture on its way to it does.
    private var isBlank: Bool {
        flight?.arriving == failure.id
    }

    var body: some View {
        // Looked for in all of the output, so once.
        let reason = reason

        HStack(spacing: 11) {
            HStack(spacing: 11) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.red)
                    .frame(width: 30, height: 30)
                    .background(.red.opacity(0.14), in: CoCoRadii.shape(8))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(details.title)
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        if let exitCode = details.exitCode {
                            Text("exit \(exitCode)")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.red)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(.red.opacity(0.14), in: Capsule())
                                .fixedSize()
                        }
                    }
                    HStack(spacing: 6) {
                        if let reason {
                            Text(reason)
                                .foregroundStyle(Color(ComposerBox.quietLabel))
                        }
                        if onAsk == nil, let note = failure.note?.firstWrittenLine {
                            Text(reason == nil ? note : "→ \(note)")
                                .foregroundStyle(.primary)
                                .layoutPriority(1)
                        }
                    }
                    .font(.system(size: 12))
                }
                .lineLimit(1)
            }
            .stripAction(
                onAsk == nil ? { onEdit(frame) } : onReveal,
                help: onAsk == nil ? "Say what to ask about it." : "Show it in the chat."
            )
            .accessibilityLabel(["Failed", failure.excerpt, reason, onAsk == nil ? failure.note : nil].compactMap(\.self).joined(separator: ", "))

            if let onAsk {
                Button(action: onAsk) {
                    HStack(spacing: 5) {
                        Image(systemName: "wrench.adjustable")
                            .font(.system(size: 11, weight: .medium))
                        Text("Ask to fix")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    // The glass swallows a bordered button's own ground.
                    .background(Color.primary.opacity(0.11), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Put it in your message. Nothing is sent until you do.")
                .transition(.opacity.combined(with: .scale(0.94, anchor: .trailing)))
            }

            ComposerTabCloseButton(title: onAsk == nil ? "Remove Failure" : "Dismiss", help: "Don’t ask about this.", action: onRemove)
        }
        .opacity(isBlank ? 0 : 1)
        .blur(radius: isBlank && !reducesMotion ? 5 : 0)
        .animation(.easeOut(duration: 0.24), value: isBlank)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.22), value: onAsk == nil)
        .padding(.horizontal, 14)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)
        }
        .padding(.horizontal, ComposerBodyShape.shoulderInset)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global).insetBy(dx: ComposerBodyShape.shoulderInset, dy: 0)
        } action: {
            frame = $0
            flight?.places[failure.id] = $0
        }
        .onDisappear { flight?.places[failure.id] = nil }
        .contextMenu {
            Group {
                if let onAsk {
                    Button("Ask to fix", systemImage: "wrench.and.screwdriver", action: onAsk)
                } else {
                    Button("Edit Request", systemImage: "pencil") { onEdit(frame) }
                }
                Button("Show Failure", systemImage: "exclamationmark.triangle", action: onReveal)
                Divider()
                Button(onAsk == nil ? "Remove" : "Dismiss", systemImage: onAsk == nil ? "trash" : "xmark", role: .destructive, action: onRemove)
            }
            .menuIcons()
        }
    }
}
#endif
