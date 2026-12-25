import Testing
@testable import CoCo

@Suite("What a version brought")
struct ReleaseHighlightsTests {

    @Test("0.0.3 has its six highlights, its betas have the same, and other versions none")
    func versions() {
        #expect(ReleaseHighlights.of("0.0.3")?.items.map(\.title) == [
            "Live Plan", "Question Cards", "Permission Picker", "/ Commands", "API Profiles", "110–119 fps",
        ])
        #expect(ReleaseHighlights.of("0.0.3-beta.1") == ReleaseHighlights.of("0.0.3"))
        #expect(ReleaseHighlights.of("0.0.2") == nil)
        #expect(ReleaseHighlights.of("0.0.30") == nil)
    }

    @Test("Each highlight shows a feature of its own")
    func features() {
        let features = ReleaseHighlights.all.flatMap(\.items).map(\.feature)
        for (index, feature) in features.enumerated() {
            #expect(!features[(index + 1)...].contains(feature))
        }
    }

    @Test("What can be set up leads to its pane")
    func actions() {
        let items = ReleaseHighlights.of("0.0.3")?.items ?? []
        #expect(items.first { $0.title == "API Profiles" }?.action?.tab == .providers)
        #expect(items.first { $0.title == "Permission Picker" }?.action?.tab == .permissions)
    }
}
