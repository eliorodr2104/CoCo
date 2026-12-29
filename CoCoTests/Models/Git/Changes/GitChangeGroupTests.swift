import Testing
@testable import CoCo

struct GitChangeGroupTests {

    private func file(_ path: String) -> GitFileChange {
        GitFileChange(path: path, oldPath: nil, status: .modified, additions: 2, deletions: 1, isBinary: false)
    }

    @Test("Files go by folder where that helps, the project's own first")
    func byFolder() {
        let groups = GitChangeGroup.groups(of: ["Sources/B.swift", "Sources/A.swift", "README.md", "Tests/A.swift"].map(file))
        #expect(groups.map(\.folder) == [nil, "Sources", "Tests"])
        #expect(groups.map { $0.files.map(\.name) } == [["README.md"], ["B.swift", "A.swift"], ["A.swift"]])
        #expect(groups[1].additions == 4 && groups[1].deletions == 2)
    }

    @Test("One list when they are all together, or each in a folder of its own", arguments: [
        ["Sources/A.swift", "Sources/B.swift"], ["README.md", "Sources/A.swift", "Tests/A.swift"], ["A.swift", "B.swift"],
    ])
    func flat(paths: [String]) {
        let groups = GitChangeGroup.groups(of: paths.map(file))
        #expect(groups.map(\.folder) == [nil])
        #expect(groups.first?.files.map(\.path) == paths)
        #expect(GitChangeGroup.groups(of: []).isEmpty)
    }
}
