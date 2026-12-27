/// Where the grammar of a language comes from.
///
/// It is asked beside the main thread, once a text in that language is read, so it may take its time: to make the
/// grammar, or one day to fetch it. A language it has none for is coloured by its words alone.
nonisolated protocol EditorGrammarRegistry: Sendable {

    /// `language` is as `EditorLanguage` has it: `swift`, `json`.
    func grammar(for language: String) async -> EditorGrammar?
}
