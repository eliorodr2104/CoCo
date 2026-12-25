import Testing
@testable import CoCo

@Suite("What a model is called where there is little room")
struct ModelInfoTests {

    @Test("Its vendor is left out, and nothing else that has a colon in it", arguments: [
        ("Google: Gemini 3 Pro", "Gemini 3 Pro"),
        ("Meta:  Llama 4: Scout", "Llama 4: Scout"),
        ("Opus 5.5", "Opus 5.5"),
        ("qwen3:32b", "qwen3:32b"),
        (": free", ": free"),
        ("Vendor:", "Vendor:"),
        (" Sonnet 5.5 ", "Sonnet 5.5"),
    ])
    func shortTitle(title: String, short: String) {
        #expect(ModelInfo(id: "model", title: title, efforts: []).shortTitle == short)
    }
}
