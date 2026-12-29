#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@Suite("File extension icon")
struct FileExtensionIconTests {

    @Test("A source file has an icon of its own, and a symbol that exists", arguments: [
        "c", "cc", "cpp", "h", "zig", "metal", "glsl", "rs", "go", "asm", "java", "kt", "dart", "fish", "sql",
        "graphql", "vue", "sh", "toml", "cmake", "dockerfile", "makefile", "tex",
    ])
    func icons(ext: String) {
        let spec = FileExtensionIcon.spec(forExtension: ext)

        #expect(spec != FileExtensionIcon.spec(forExtension: ""))
        #expect(NSImage(systemSymbolName: spec.symbolName, accessibilityDescription: nil) != nil)
        #expect(NSColor(named: spec.colorName) != nil)
    }

    @Test("A name that ends as a web domain does is not taken for a file's", arguments: ["cc", "fish", "pl", "TF"])
    func domains(ext: String) {
        #expect(!FileExtensionIcon.isKnown(ext))
    }
}
#endif
