#if os(macOS)
import SwiftUI

extension EnvironmentValues {

    /// Where an editor has the grammar of a language from; nil where there is none, as in previews.
    @Entry var editorGrammars: (any EditorGrammarRegistry)?
}
#endif
