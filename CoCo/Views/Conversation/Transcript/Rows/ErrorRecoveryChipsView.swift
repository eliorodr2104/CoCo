#if os(macOS)
import AppKit
import SwiftUI

/// Renders suggested terminal recovery commands beneath borderless error text using the shared
/// Xcode-style `CodeBoxView`. Copy only ever copies; Run executes the command in the app's terminal.
struct ErrorRecoveryChipsView: View {

    let suggestions: [TerminalCommandSuggestion]
    let style      : TranscriptStyle
    let onRun      : (TerminalCommandSuggestion) -> Void
    var onCopy     : (String) -> Void = { command in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 8
        ) {
            ForEach(suggestions) { suggestion in
                CodeBoxView(
                    code          : suggestion.command,
                    language      : "bash",
                    title         : suggestion.label,
                    showsRunButton: true,
                    isRunEnabled  : true,
                    onCopy        : {
                        onCopy(suggestion.command)
                    },
                    onRun         : {
                        onRun(suggestion)
                    }
                )
            }
        }
        .frame(
            maxWidth : .infinity,
            alignment: .leading
        )
        .environment(\.cocoTheme, style.theme)
        .environment(\.editorTypography, style.editorTypography)
    }
}
#endif
