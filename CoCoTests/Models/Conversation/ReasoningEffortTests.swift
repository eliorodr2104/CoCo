import Foundation
import Testing
@testable import CoCo

@Suite("Reasoning effort")
struct ReasoningEffortTests {

    @Test("What earlier versions saved is read, and written the same", arguments: ["low", "medium", "high", "xhigh", "max", "ultra", "hyper"])
    func roundTrip(name: String) throws {
        let saved     = Data(#"{"effort":"\#(name)","model":"m","provider":"codex"}"#.utf8)
        let selection = try JSONDecoder().decode(ModelSelection.self, from: saved)
        #expect(selection.effort.rawValue == name && selection.permissionMode == nil)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(selection) == saved)
    }

    @Test("A name of its own reads well, and a blank one is none")
    func titles() {
        #expect(ReasoningEffort.presets.map(\.title) == ["Low", "Medium", "High", "XHigh", "Max", "Ultra"])
        #expect(ReasoningEffort(rawValue: "very_high")?.title == "Very High")
        #expect(ReasoningEffort(rawValue: " ") == nil)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([ReasoningEffort].self, from: Data(#"[""]"#.utf8)) }
    }

    @Test("A level is sent where the agent offers it, and not through another maker's tool")
    func accepted() throws {
        let hyper = try #require(ReasoningEffort(rawValue: "hyper"))
        let codex = ModelSelection(provider: .codex, model: "m", effort: hyper)
        #expect(codex.acceptedEffort() == nil)
        #expect(codex.acceptedEffort(offered: [.low, hyper]) == hyper)
        #expect(ModelSelection(provider: .cliProxy, model: "m", effort: hyper).acceptedEffort(offered: [hyper]) == nil)
    }
}
