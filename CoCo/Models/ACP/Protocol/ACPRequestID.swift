import Foundation

/// The ID an agent gave a request of its own. JSON-RPC allows numbers and strings, and the answer has to carry
/// the very same one.
nonisolated enum ACPRequestID: Sendable, Hashable, ExpressibleByIntegerLiteral {

    case int(Int)
    case string(String)

    init(integerLiteral value: Int) {
        self = .int(value)
    }

    init?(_ json: JSONValue?) {
        if let number = json?.intValue {
            self = .int(number)
        } else if let text = json?.stringValue {
            self = .string(text)
        } else {
            return nil
        }
    }

    var jsonValue: JSONValue {
        switch self {
        case .int(let number):  .number(Double(number))
        case .string(let text): .string(text)
        }
    }
}
