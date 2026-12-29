import Foundation
import Testing
@testable import CoCo

struct JSONValueTests {

    @Test("Round-trips all JSON value kinds through Codable")
    func roundTripsAllKinds() throws {
        let original: JSONValue = .object([
            "nullValue": .null,
            "boolTrue": .bool(true),
            "boolFalse": .bool(false),
            "intNumber": .number(42),
            "floatNumber": .number(3.5),
            "text": .string("hello"),
            "list": .array([.number(1), .string("two"), .bool(false)]),
            "nested": .object(["key": .string("value")]),
        ])

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)

        #expect(decoded == original)
    }

    @Test("Accessors return typed values only for matching cases")
    func typedAccessors() {
        #expect(JSONValue.string("abc").stringValue == "abc")
        #expect(JSONValue.number(1).stringValue == nil)

        #expect(JSONValue.bool(true).boolValue == true)
        #expect(JSONValue.number(1).boolValue == nil)

        #expect(JSONValue.number(7).intValue == 7)
        #expect(JSONValue.number(-3).intValue == -3)
        #expect(JSONValue.number(3.5).intValue == nil)
        #expect(JSONValue.number(.infinity).intValue == nil)
        #expect(JSONValue.number(.nan).intValue == nil)
        #expect(JSONValue.string("7").intValue == nil)

        #expect(JSONValue.array([.null]).arrayValue == [.null])
        #expect(JSONValue.object([:]).arrayValue == nil)

        #expect(JSONValue.object(["a": .number(1)]).objectValue == ["a": .number(1)])
        #expect(JSONValue.array([]).objectValue == nil)
    }

    @Test("Subscript looks up object keys and returns nil for non-objects")
    func subscriptLookup() {
        let object: JSONValue = .object([
            "sessionId": .string("s-123"),
            "nested": .object(["ok": .bool(true)]),
        ])

        #expect(object["sessionId"]?.stringValue == "s-123")
        #expect(object["nested"]?["ok"]?.boolValue == true)
        #expect(object["missing"] == nil)
        #expect(JSONValue.array([.string("a")])["0"] == nil)
        #expect(JSONValue.null["anything"] == nil)
    }
}
