#if os(macOS)
import Testing
@testable import CoCo

@Suite("Code language style")
struct CodeLanguageStyleTests {

    @Test("A language is called by its name, and a short one without any is written large", arguments: [
        ("swift", "Swift"), ("m", "Objective-C"), ("mm", "Objective-C++"), ("cc", "C++"), ("kt", "Kotlin"), ("rb", "Ruby"),
        ("go", "Go"), ("sh", "SH"), ("toml", "TOML"), ("xml", "XML"), ("graphql", "graphql"),
    ])
    func names(ending: String, name: String) {
        #expect(CodeLanguageStyle.name(forExtension: ending) == name)
    }
}
#endif
