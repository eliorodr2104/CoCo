import Foundation
import Testing
@testable import CoCo

@Suite("The words of the update")
struct UpdateWordingTests {

    @Test("What changed of a version starts at the first number that is not the same", arguments: [
        ("0.0.2", "0.0.3", "0.0.", "3"),
        ("0.0.9", "0.0.10", "0.0.", "10"),
        ("0.0.9", "0.1.0", "0.", "1.0"),
        ("0.9.9", "1.0.0", "", "1.0.0"),
        ("0.0.3-beta.1", "0.0.3-beta.2", "0.0.3-beta.", "2"),
        ("1.0", "1.0.1", "1.0.", "1"),
        ("1.0.1", "1.0.1", "1.0.1", ""),
    ])
    func change(old: String, new: String, same: String, changed: String) {
        #expect(UpdateWording.change(from: old, to: new) == (same, changed))
    }

    @Test("One unit is enough for two amounts that share it")
    func received() {
        func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
        let part = 5.9.formatted(), whole = size(9_400_000)
        #expect(UpdateWording.received(5_900_000, of: 9_400_000) == "\(part) / \(whole)")
        #expect(UpdateWording.received(0, of: 9_400_000) == "0 / \(whole)")
        #expect(UpdateWording.received(400_000, of: 9_400_000) == "\(size(400_000)) / \(whole)")
        #expect(UpdateWording.received(20_000_000, of: 9_400_000).hasSuffix("/ \(whole)"))
        #expect(UpdateWording.received(5_900_000, of: nil) == size(5_900_000))
    }
}
