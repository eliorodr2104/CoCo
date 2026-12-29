import Foundation
import Testing
@testable import CoCo

struct CLIProxyModelTests {

    @Test("Each model is there once, in the order of names")
    func sortsAndDeduplicates() throws {
        let data   = StubServer.list(["gpt-10", "gpt-5.4", " gpt-5.4 ", "claude-opus-4-6", "", "gpt-10"])
        let models = try #require(CLIProxyModel.list(from: data))
        #expect(models.map(\.id) == ["claude-opus-4-6", "gpt-5.4", "gpt-10"])
        #expect(models.map(\.info.title) == ["Opus 4.6", "GPT-5.4", "GPT-10"])
    }

    @Test("Anything else is not a list of models", arguments: ["", "<html>", "[]", "{}", #"{"data":[{"id":4}]}"#])
    func refuses(_ text: String) {
        #expect(CLIProxyModel.list(from: Data(text.utf8)) == nil)
    }

    @Test("A server may have no models")
    func empty() {
        #expect(CLIProxyModel.list(from: Data(#"{"data":[]}"#.utf8)) == [])
    }
}
