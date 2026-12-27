#if os(macOS)
import AppKit
import SwiftUI

/// A command to run, on a ground of its own inside a card: copied, or run right here in a terminal under it.
struct ProviderCommandBox: View {

    private static let terminalHeight: CGFloat = 190

    let command: String
    var title  : String?
    /// What follows once it ran well. Nil for a command that a button beside it runs.
    var onRan  : (() -> Void)?

    @State
    private var run = ProviderCommandRun()

    @Environment(\.terminalRegistry)
    private var registry

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(spacing: 0) {
            CodeBoxView(
                code          : command,
                language      : "bash",
                title         : title,
                showsRunButton: registry != nil && onRan != nil && !run.isGoing,
                isRunEnabled  : true,
                onCopy        : {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                },
                onRun         : start
            )
            // The system's second and third ranks are too faint on these grounds.
            .foregroundStyle(.primary, SettingsInk.quiet, SettingsInk.quiet)
            // Its own corners are round: the terminal goes on right under them.
            .background(Color(theme.surfaceColorName))
            // It brings the surface of a card with it. On a light panel that is a well already, and a dark one is lifted
            // to the tone of the others.
            .overlay {
                Color.white.opacity(colorScheme == .dark ? 0.075 : 0)
                    .allowsHitTesting(false)
            }

            if let session = run.session {
                terminal(session)
                    .transition(.opacity)
            }
        }
        .clipShape(CoCoRadii.shape(CoCoRadii.codeBox))
        .overlay {
            CoCoRadii.shape(CoCoRadii.codeBox)
                .strokeBorder(Color.primary.opacity(ProviderSurface.hairline))
                .allowsHitTesting(false)
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: run.session?.id)
        .onDisappear { run.close() }
    }

    private func terminal(_ session: any TerminalSessionProtocol) -> some View {
        TerminalSessionView(session: session, terminals: nil, onClose: run.close)
            .frame(height: Self.terminalHeight)
            .overlay(alignment: .topTrailing) {
                ProviderIconButton(
                    title : run.isGoing ? "Stop" : "Close terminal",
                    symbol: run.isGoing ? "stop.fill" : "xmark",
                    action: run.close
                )
                // Beside its scroller.
                .padding(.top, 8)
                .padding(.trailing, 16)
            }
            .task(id: session.id) { await focus(session) }
    }

    private func start() {
        guard let registry else { return }

        Task {
            if await run.start(command, in: registry) { onRan?() }
        }
    }

    /// Signing in asks for keys at once. Its view is there a moment after the session is.
    private func focus(_ session: any TerminalSessionProtocol) async {
        for _ in 0 ..< 60 {
            if session.isAttached, let view = Optional(session.attachHostView()), let window = view.window {
                window.makeFirstResponder(view)
                return
            }
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
        }
    }
}
#endif
