import Testing
@testable import CoCo

@Suite("Changed effort labels")
struct EffortLabelDiffTests {

    @Test("Only the words that are new in their place are told", arguments: [
        (["Low", "Medium", "High"], ["Low", "Medium", "High", "XHigh"], [3]),
        (["Low", "Medium", "High", "XHigh"], ["Low", "Medium", "High"], []),
        (["Low", "Medium", "High"], ["Low", "Medium", "High"], []),
        (["Low", "Medium", "High"], ["Low", "High", "Max"], [1, 2]),
        (["Low", "Max"], ["Minimal", "Max"], [0]),
        ([], ["Low", "High"], [0, 1]),
        (["Low"], [], []),
    ] as [([String], [String], [Int])])
    func changed(old: [String], new: [String], expected: [Int]) {
        #expect(EffortLabelDiff.changed(from: old, to: new) == expected)
    }
}
