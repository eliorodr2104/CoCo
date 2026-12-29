#if os(macOS)
import SwiftUI

/// Why a file is not shown, in its place, and what can be done with it instead.
struct EditorFileNote: View {

    let problem : EditorFileProblem
    /// Opens the file in the app the system has for it.
    let onOpen  : () -> Void
    let onRetry : () -> Void
    /// What Esc does, where the file is only looked at.
    var onEscape: (() -> Void)?

    @FocusState
    private var isFocused: Bool

    var body: some View {
        InspectorNote(
            symbol : problem.symbol,
            title  : problem.title,
            message: problem.message,
            action : problem.opensElsewhere ? ("Open in Default App", onOpen) : ("Try Again", onRetry)
        )
        // There is no text to have the keyboard.
        .focusable(onEscape != nil)
        .focusEffectDisabled()
        .focused($isFocused)
        .onExitCommand(perform: onEscape)
        .onAppear { isFocused = onEscape != nil }
    }
}
#endif
