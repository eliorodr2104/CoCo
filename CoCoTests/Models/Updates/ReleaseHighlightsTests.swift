import CoreGraphics
import Foundation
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

    @Test("Every sketch has as many blocks, all of them inside the canvas, and no two are the same")
    func sketches() {
        let canvas   = CGRect(origin: .zero, size: HighlightSketch.size)
        let sketches = ReleaseHighlights.all.flatMap(\.items).map(\.sketch)
        for sketch in sketches {
            #expect(sketch.blocks.count == HighlightSketch.count)
            #expect(sketch.blocks.allSatisfy { canvas.contains($0.frame) })
        }
        for (index, sketch) in sketches.enumerated() {
            #expect(!sketches[(index + 1)...].contains(sketch))
        }
    }

    @Test("What can be set up leads to its pane")
    func actions() {
        let items = ReleaseHighlights.of("0.0.3")?.items ?? []
        #expect(items.first { $0.title == "API Profiles" }?.action?.tab == .providers)
        #expect(items.first { $0.title == "Permission Picker" }?.action?.tab == .permissions)
    }

    @Test("The feed's notes are lines of a name and what is said of it")
    func notes() {
        #expect(UpdateNotes.lines(of: "- Live Plan: steps\n\n  / Commands: find: them \n") == ["Live Plan: steps", "/ Commands: find: them"])
        #expect(UpdateNotes.lines(of: nil).isEmpty)
        #expect(UpdateNotes.parts(of: "/ Commands: find: them") == ("/ Commands", "Find: them"))
        #expect(UpdateNotes.parts(of: "Faster") == ("Faster", nil))
    }
}
