#if os(macOS)
import SwiftUI

/// The text of a document, to be read or written.
struct CodeEditor: NSViewRepresentable {

    let document: EditorDocument
    /// What Esc does in a text that is only to be looked at.
    var onEscape: (() -> Void)?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.editorTypography)
    private var typography

    @Environment(\.editorPreferences)
    private var preferences

    @Environment(\.editorGrammars)
    private var grammars

    @Environment(\.editorShortcuts)
    private var shortcuts

    private var style: EditorStyle {
        EditorStyle(theme: theme, appearance: colorScheme, typography: typography, preferences: preferences)
    }

    func makeNSView(context: Context) -> CodeEditorHost {
        let known = document.surface as? CodeEditorSurface
        let host  = CodeEditorHost(known ?? CodeEditorSurface(document: document, style: style, grammars: grammars))
        if known == nil { document.attach(host.surface) }
        return host
    }

    func updateNSView(_ host: CodeEditorHost, context: Context) {
        host.onEscape = onEscape
        host.surface.shortcuts = shortcuts
        host.surface.show(style, isEditable: document.isWritable)
    }
}
#endif
