#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("Snapshot of a text")
struct NSTextStorageSnapshotTests {

    /// With these letters and lengths `string` would give one that ends in other letters after the last step.
    @Test("It stays as it was taken, whatever is done to the text afterwards")
    func stays() {
        let storage = NSTextStorage()
        func write(_ letter: String, _ count: Int, over length: Int) {
            storage.replaceCharacters(in: NSRange(location: 0, length: length), with: String(repeating: letter, count: count))
        }
        write("α", 1, over: 0)
        write("β", 9_000, over: 0)
        write("γ", 6, over: storage.length)
        write("δ", 11_000, over: 0)
        let snapshot = storage.snapshot
        write("ε", 6, over: storage.length)
        #expect(snapshot == String(repeating: "δ", count: 11_000) + "γγγγγγ")
        #expect(storage.snapshot == "εεεεεε")
    }
}
#endif
