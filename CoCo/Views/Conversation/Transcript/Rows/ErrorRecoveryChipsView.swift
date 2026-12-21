#if os(macOS)
import SwiftUI

/// Renders suggested terminal recovery commands beneath borderless error text using the shared
/// Xcode-style `CodeBoxView`, with active Copy and disabled Run until the embedded terminal lands.
struct ErrorRecoveryChipsView: View {

    let suggestions: [TerminalCommandSuggestion]
    let style      : TranscriptStyle
    let onRun      : (TerminalCommandSuggestion) -> Void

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
                    isRunEnabled  : false,
                    onCopy        : {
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
