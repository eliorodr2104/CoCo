#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Files on the diff's glass", .serialized, .timeLimit(.minutes(1)))
struct DiffFileListTests {

    /// A file as it moves: how much of its lines is seen, and where they begin.
    private struct Step {

        let shown: CGFloat
        let top  : CGFloat
    }

    private static let head: CGFloat = 40

    /// The card at rest, with the first file open.
    private func open(_ comparison: GitComparison = .uncommitted, reducesMotion: Bool = false) async throws -> DiffCardBench {
        let bench = try await DiffCardBench(reducesMotion: reducesMotion)
        bench.changes.selectComparison(comparison)
        bench.open()
        try await bench.rest(on: "File10.swift")
        return bench
    }

    private func steps(of path: String, in bench: DiffCardBench, to isOpen: Bool, _ start: () -> Void) async throws -> [Step] {
        var steps: [Step] = []
        start()
        try await bench.rest(on: path, isOpen: isOpen) {
            if let shown = bench.shown(of: path), let top = bench.top(of: path) { steps.append(Step(shown: shown, top: top)) }
        }
        return steps
    }

    private func select(_ path: String, in bench: DiffCardBench) async throws {
        bench.changes.select(try #require(bench.changes.files.first { $0.path == path }))
        try await bench.rest(on: path)
    }

    @Test("The lines of a file close as they open, little by little, and its name keeps still over them")
    func foldsBothWays() async throws {
        let bench = try await open()
        defer { bench.window.close() }
        let path  = "File10.swift"
        let top   = try #require(bench.top(of: path))
        let whole = try #require(bench.shown(of: path))
        #expect(whole > 200)
        let press = { bench.press(at: top - Self.head / 2) }

        let closing = try await steps(of: path, in: bench, to: false, press)
        #expect(closing.allSatisfy { abs($0.top - top) <= 0.5 })
        #expect(zip(closing, closing.dropFirst()).allSatisfy { $1.shown <= $0.shown + 0.5 })
        #expect(Set(closing.map(\.shown)).filter { $0 > 5 && $0 < whole - 5 }.count >= 4, "It closed at once: \(closing.map(\.shown))")
        // Gone only once nothing of them is seen.
        #expect(try #require(closing.last).shown < 1)

        let opening = try await steps(of: path, in: bench, to: true, press)
        #expect(opening.allSatisfy { abs($0.top - top) <= 0.5 })
        #expect(zip(opening, opening.dropFirst()).allSatisfy { $1.shown >= $0.shown - 0.5 })
        #expect(Set(opening.map(\.shown)).filter { $0 > 5 && $0 < whole - 5 }.count >= 4, "It opened at once: \(opening.map(\.shown))")
        #expect(opening.last?.shown == whole)
    }

    @Test("The file that is pressed stays under the pointer as a long one closes over it")
    func staysUnderThePointer() async throws {
        let bench = try await open(.branch(base: "main"))
        defer { bench.window.close() }
        let list  = try #require(bench.list)
        try await select("File20.swift", in: bench)
        let long  = try #require(bench.lines(of: "File20.swift"))
        #expect(long.frame.height > 1800)

        // Its end is in sight, with the next file under it.
        let foot  = try #require(bench.top(of: "File20.swift")) + long.frame.height
        list.contentView.scroll(to: NSPoint(x: 0, y: (list.contentView.bounds.minY + foot - 240).rounded()))
        try await bench.rest(on: "File20.swift")
        let name  = try #require(bench.top(of: "File20.swift")) + long.frame.height + 14
        #expect(abs(name - 254) <= 1)
        let steps = try await steps(of: "File21.swift", in: bench, to: true) { bench.press(at: name + Self.head / 2) }
        #expect(bench.changes.selectedPath == "File21.swift")
        #expect(steps.count > 20)
        // `name` is off by the pixel that the frames of views are rounded to, and so is each step.
        #expect(steps.allSatisfy { abs($0.top - name - Self.head) <= 1.5 }, "It went from \(name + Self.head) to \(steps.map(\.top))")
        #expect(bench.lines(of: "File20.swift") == nil)
        // At rest the list holds nothing over the files or under them any more.
        let lines = try #require(bench.lines(of: "File21.swift"))
        #expect(list.documentView?.frame.height == DiffFileLayout(count: 50, rooms: [11: lines.height(forWidth: lines.frame.width) + 14]).height)
    }

    @Test("One asked for from elsewhere is brought to the top, however far it is, and at once in another comparison")
    func bringsFilesToTheTop() async throws {
        let bench = try await open()
        defer { bench.window.close() }
        let top   = try #require(bench.top(of: "File10.swift"))

        bench.changes.selectComparison(.branch(base: "main"))
        try await bench.watch(for: 0.6) {}
        try await bench.rest(on: "File10.swift")
        #expect(bench.top(of: "File10.swift") == top)

        for path in ["File20.swift", "File40.swift", "File11.swift"] {
            try await select(path, in: bench)
            let now = try #require(bench.top(of: path))
            #expect(abs(now - top) <= 1, "\(path) is at \(now)")
        }
    }

    @Test("Under Reduce Motion the lines are there at once, and gone at once")
    func keepsStillUnderReduceMotion() async throws {
        let bench = try await open(reducesMotion: true)
        defer { bench.window.close() }
        let path  = "File10.swift"
        let top   = try #require(bench.top(of: path))
        let whole = try #require(bench.shown(of: path))

        for isOpen in [false, true] {
            let steps = try await steps(of: path, in: bench, to: isOpen) { bench.press(at: top - Self.head / 2) }
            #expect(steps.allSatisfy { $0.top == top && ($0.shown == whole || $0.shown == 0) }, "\(steps.map(\.shown))")
        }
        #expect(bench.shown(of: path) == whole)
    }
}
#endif
