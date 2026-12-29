import Foundation

/// The form of an agent's `elicitation/create`, as questions a card can ask one after the other.
nonisolated struct ACPElicitationForm: Sendable {

    private enum Kind: Sendable {
        case one, many, flag, text, number, integer
    }

    private struct Field: Sendable {
        let name       : String
        let kind       : Kind
        let prompt     : String
        let detail     : String?
        let options    : [AgentInteraction.ChoiceOption]
        /// The field that takes what the person writes instead of choosing.
        let writtenName: String?
        let isRequired : Bool

        /// A new card each time, as what was answered is not asked again on the same one.
        var card: AgentInteraction {
            let isWritten = [.text, .number, .integer].contains(kind)
            return AgentInteraction(
                kind: .question(
                    prompt                 : prompt,
                    detail                 : detail,
                    options                : isWritten && !isRequired ? [.init(id: "", label: "Leave empty")] : options,
                    allowsMultipleSelection: kind == .many,
                    allowsOther            : isWritten || writtenName != nil
                )
            )
        }

        /// What the answer puts in the form, or nil when the field cannot hold it.
        func content(picked: [String], other: String?) -> [String: JSONValue]? {
            switch kind {
            case .one, .many:
                var content: [String: JSONValue] = [:]
                if kind == .many { content[name] = .array(picked.map(JSONValue.string)) }
                if kind == .one, let choice = picked.first { content[name] = .string(choice) }
                if let writtenName, let other { content[writtenName] = .string(other) }
                return content
            case .flag:
                return picked.first.map { [name: .bool($0 == "true")] }
            case .text, .number, .integer:
                guard let other else { return isRequired ? nil : [:] }

                let value: JSONValue? = switch kind {
                case .number:  Double(other).flatMap { $0.isFinite ? .number($0) : nil }
                case .integer: Int(other).map { .number(Double($0)) }
                default:       .string(other)
                }
                return value.map { [name: $0] }
            }
        }
    }

    /// What is said when the agent has no words of its own. Antigravity sends just these, with the question in the title.
    private static let wordless = "The agent has a question."

    /// The agent's words over all of it.
    private let message: String
    private let fields : [Field]

    /// Nil when the agent needs something no card can ask for.
    init?(_ params: JSONValue) {
        message = params["message"]?.stringValue ?? Self.wordless

        let schema   = params["requestedSchema"]
        let known    = schema?["properties"]?.objectValue ?? [:]
        let required = Set((schema?["required"]?.arrayValue ?? []).compactMap(\.stringValue))
        // ponytail: `JSONValue` does not keep the agent's own order, so the names give it: "question_2", "question_10".
        let names    = known.keys.sorted { $0.compare($1, options: .numeric) == .orderedAscending }
        let choices  = known.mapValues(Self.choices(of:))

        // Every agent has its own name for the field of free text, which always begins with its question's.
        var written: [String: String] = [:]
        for name in names where known[name]?["type"]?.stringValue == "string" && choices[name]?.isEmpty == true && !required.contains(name) {
            let owner = names
                .filter { known[$0]?["type"]?.stringValue != "boolean" && choices[$0]?.isEmpty == false }
                .filter { name.hasPrefix($0) && name.dropFirst($0.count).first?.isNumber == false }
                .max { $0.count < $1.count }
            if let owner, written[owner] == nil { written[owner] = name }
        }

        let asked = names.filter { !written.values.contains($0) }
        var fields: [Field] = []
        for name in asked {
            let field   = known[name] ?? .null
            let options = choices[name] ?? []
            let kind: Kind
            switch field["type"]?.stringValue {
            case "array" where !options.isEmpty: kind = .many
            case "boolean":                      kind = .flag
            case "number":                       kind = .number
            case "integer":                      kind = .integer
            case "string", nil:
                kind = options.isEmpty ? .text : .one
            default:
                guard !required.contains(name) else { return nil }
                continue
            }
            let title  = field["title"]?.stringValue
            let about  = field["description"]?.stringValue
            let isSaid = asked.count == 1 && message != Self.wordless
            let prompt = isSaid ? message : title ?? about ?? (asked.count == 1 ? message : name)
            let hint: String? = switch kind {
            case .number:  "Answer with a number."
            case .integer: "Answer with a whole number."
            default:       nil
            }
            let detail = [title, about ?? message, hint].compactMap(\.self).filter { !$0.isEmpty && $0 != prompt && $0 != Self.wordless }
            fields.append(
                Field(
                    name       : name,
                    kind       : kind,
                    prompt     : prompt,
                    detail     : detail.isEmpty ? nil : detail.joined(separator: "\n"),
                    options    : options,
                    writtenName: written[name],
                    isRequired : required.contains(name)
                )
            )
        }
        self.fields = fields
    }

    /// Asks all of it, and returns the result the agent waits for. One question skipped or withdrawn cancels the form.
    func result(
        asking handler: any ProviderPermissionHandling,
        in sessionID  : String,
        of provider   : ModelProvider
    ) async -> JSONValue {
        let cancelled: JSONValue = .object(["action": .string("cancel")])
        guard !fields.isEmpty else {
            // Nothing to fill in: the agent wants a yes, which only the person can give.
            let card = AgentInteraction(
                kind: .question(
                    prompt                 : message,
                    detail                 : nil,
                    options                : [.init(id: "accept", label: "Accept"), .init(id: "decline", label: "Decline")],
                    allowsMultipleSelection: false,
                    allowsOther            : false
                )
            )
            guard case .answered(let picked, _, _) = await handler.answer(card, in: sessionID, of: provider),
                  !Task.isCancelled else { return cancelled }

            return picked == ["accept"]
                ? .object(["action": .string("accept"), "content": .object([:])])
                : .object(["action": .string("decline")])
        }

        var content: [String: JSONValue] = [:]
        for field in fields {
            var given: [String: JSONValue]?
            // Asked again when it is no number and has to be one.
            while given == nil {
                guard case .answered(let picked, _, let other) = await handler.answer(field.card, in: sessionID, of: provider),
                      !Task.isCancelled else { return cancelled }

                given = field.content(picked: picked, other: other)
            }
            content.merge(given ?? [:]) { _, new in new }
        }
        return .object(["action": .string("accept"), "content": .object(content)])
    }

    private static func choices(of field: JSONValue) -> [AgentInteraction.ChoiceOption] {
        if field["type"]?.stringValue == "boolean" {
            return [.init(id: "true", label: "Yes"), .init(id: "false", label: "No")]
        }
        let values = field["type"]?.stringValue == "array" ? field["items"] : field
        if let titled = (values?["oneOf"] ?? values?["anyOf"])?.arrayValue {
            return titled.compactMap { choice in
                choice["const"]?.stringValue.map {
                    .init(id: $0, label: choice["title"]?.stringValue ?? $0, detail: choice["description"]?.stringValue)
                }
            }
        }
        let labels = values?["enumNames"]?.arrayValue ?? []
        return (values?["enum"]?.arrayValue ?? []).enumerated().compactMap { index, value in
            value.stringValue.map { .init(id: $0, label: labels.indices.contains(index) ? labels[index].stringValue ?? $0 : $0) }
        }
    }
}
