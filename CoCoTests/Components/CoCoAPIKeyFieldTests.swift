#if os(macOS)
import Testing
@testable import CoCo

struct CoCoAPIKeyFieldTests {

    @Test("Empty and blank keys have no preview", arguments: ["", " ", "   \n\t "])
    func blankKeys(key: String) {
        #expect(CoCoAPIKeyField.maskedPreview(for: key) == nil)
    }

    @Test("Keys of up to four characters are fully hidden", arguments: ["a", "ab", "abc", "abcd"])
    func tinyKeys(key: String) throws {
        let preview = try #require(CoCoAPIKeyField.maskedPreview(for: key))
        #expect(preview.prefix.isEmpty)
        #expect(preview.suffix.isEmpty)
        #expect(preview.hiddenCount == key.count)
    }

    @Test("Keys of five to eight characters show only two trailing ones", arguments: ["abcde", "abcdef", "abcdefg", "abcdefgh"])
    func shortKeys(key: String) throws {
        let preview = try #require(CoCoAPIKeyField.maskedPreview(for: key))
        #expect(preview.prefix.isEmpty)
        #expect(preview.suffix == String(key.suffix(2)))
        #expect(preview.hiddenCount == key.count - 2)
    }

    @Test("A twelve character key shows no prefix")
    func twelveCharacters() throws {
        let preview = try #require(CoCoAPIKeyField.maskedPreview(for: "abcdefgh4f9a"))
        #expect(preview.prefix.isEmpty)
        #expect(preview.hiddenCount == 8)
        #expect(preview.suffix == "4f9a")
    }

    @Test(
        "Long keys show four characters at each end and no middle ones",
        arguments: [
            ("sk-p", "MMMMMMMM", "4f9a"),
            ("sk-p", "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM", "4f9a"),
            ("AIza", "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM", "9zQ1")
        ]
    )
    func realisticKeys(lead: String, middle: String, tail: String) throws {
        let preview = try #require(CoCoAPIKeyField.maskedPreview(for: "  \(lead)\(middle)\(tail)\n"))
        #expect(preview.prefix == lead)
        #expect(preview.suffix == tail)
        #expect(preview.hiddenCount == middle.count)
        #expect(!(preview.prefix + preview.suffix).contains("M"))
    }

    @Test("At every length the shown parts are only the ends of the key")
    func neverShowsMiddle() throws {
        for length in 1...64 {
            let key     = String((0..<length).compactMap { UnicodeScalar(0x4E00 + $0).map(Character.init) })
            let preview = try #require(CoCoAPIKeyField.maskedPreview(for: key))
            let shown   = preview.prefix.count + preview.suffix.count

            #expect(key.hasPrefix(preview.prefix))
            #expect(key.hasSuffix(preview.suffix))
            #expect(preview.hiddenCount + shown == length)
            #expect(shown <= length / 2 || (length >= 5 && length <= 8 && shown == 2))
            #expect(length > 8 || shown <= 2)
        }
    }
}
#endif
