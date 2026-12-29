#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

@MainActor
struct ChangeTreeScrollTests {

    private func sampleGroups() -> [GitChangeGroup] {
        GitChangeGroup.groups(of: [
            GitFileChange(path: "README.md", oldPath: nil, status: .modified, additions: 2, deletions: 1, isBinary: false),
            GitFileChange(path: "Sources/A.swift", oldPath: nil, status: .modified, additions: 3, deletions: 0, isBinary: false),
            GitFileChange(path: "Sources/B.swift", oldPath: nil, status: .modified, additions: 5, deletions: 2, isBinary: false),
        ])
    }

    @Test("Never scrolls when the whole tree fits in the viewport")
    func skipsScrollWhenTreeFits() {
        let groups = sampleGroups()
        let total = ChangeTree.totalHeight(of: groups, folded: [])
        #expect(!ChangeTree.needsScroll(for: "Sources/B.swift", in: groups, folded: [], viewportHeight: total))
        #expect(!ChangeTree.needsScroll(for: "Sources/B.swift", in: groups, folded: [], viewportHeight: total + 120))
    }

    @Test("Scrolls only when the tree overflows and the chosen row is unfolded")
    func scrollsWhenTreeOverflows() {
        let groups = sampleGroups()
        let total = ChangeTree.totalHeight(of: groups, folded: [])
        #expect(ChangeTree.needsScroll(for: "Sources/B.swift", in: groups, folded: [], viewportHeight: total - 40))
        #expect(!ChangeTree.needsScroll(for: "Sources/B.swift", in: groups, folded: ["Sources"], viewportHeight: total - 40))
        #expect(!ChangeTree.needsScroll(for: "Sources/B.swift", in: groups, folded: [], viewportHeight: 0))
    }

    @Test("Not in sight in the few points a closed Details leaves it, and in sight with room for the head and a file")
    func isInSight() {
        let least = ChangeTree.headHeight + ChangeFileRow.height
        #expect(!ChangeTree.isInSight(viewportHeight: 0))
        #expect(!ChangeTree.isInSight(viewportHeight: 24))
        #expect(!ChangeTree.isInSight(viewportHeight: least))
        #expect(ChangeTree.isInSight(viewportHeight: least + 1))
    }

    @Test("Total height drops by collapsed folder files")
    func accountsForFoldedFolders() {
        let groups = sampleGroups()
        let expanded = ChangeTree.totalHeight(of: groups, folded: [])
        let folded = ChangeTree.totalHeight(of: groups, folded: ["Sources"])
        #expect(expanded - folded == 2 * ChangeFileRow.height)
    }
}
#endif
