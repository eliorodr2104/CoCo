import Foundation

/// A command an agent offers by name, as `/compact`. It is sent as the words it is.
nonisolated struct AgentCommand: Sendable, Hashable, Identifiable {

    /// More than Claude lists with many plugins, about 260: a menu longer than this helps nobody.
    static let limit = 500
    /// A skill describes itself in a whole paragraph, of which one line is shown.
    private static let detailLimit = 200

    /// Without its slash.
    let name  : String
    let detail: String?
    /// What to write after the name.
    let hint  : String?
    /// The name as it is looked for, made once and not at every key.
    let key   : String
    /// Told apart once, where the command is read, and not where it is drawn.
    let kind  : AgentCommandKind

    var id: String { name }

    init?(
        name  : String,
        detail: String? = nil,
        hint  : String? = nil
    ) {
        let bare = name.hasPrefix("/") ? String(name.dropFirst()) : name
        guard !bare.isEmpty, !bare.contains(where: \.isWhitespace) else { return nil }

        self.name   = bare
        self.detail = detail.flatMap { $0.isEmpty ? nil : String($0.prefix(Self.detailLimit)) }
        self.hint   = hint.flatMap { $0.isEmpty ? nil : $0 }
        self.key    = bare.lowercased()
        self.kind   = AgentCommandKind(key: key, detail: self.detail)
    }

    /// The commands in `json`, each name once. Claude has the hint under `argumentHint`, ACP under `input`.
    static func list(in json: JSONValue?) -> [AgentCommand] {
        var names   : Set<String> = []
        var commands: [AgentCommand] = []
        for item in json?.arrayValue ?? [] where commands.count < limit {
            let command = AgentCommand(
                name  : item["name"]?.stringValue ?? "",
                detail: item["description"]?.stringValue,
                hint  : (item["argumentHint"] ?? item["input"]?["hint"])?.stringValue
            )
            if let command, names.insert(command.name).inserted { commands.append(command) }
        }
        return commands
    }

    /// What `draft` looks for: the word after a slash that begins it, as long as there is nothing else.
    static func query(in draft: String) -> String? {
        guard draft.first == "/" else { return nil }

        // No name is as long, and a pasted text is not read to its end.
        let word = draft.dropFirst().prefix(101)
        guard word.count <= 100, !word.contains(where: \.isWhitespace) else { return nil }

        return word.lowercased()
    }

    /// The commands whose name has `query` in it, first those that begin with it.
    static func matching(_ query: String, in commands: [AgentCommand]) -> [AgentCommand] {
        guard !query.isEmpty else { return commands }

        var first: [AgentCommand] = []
        var rest : [AgentCommand] = []
        for command in commands {
            if command.key.hasPrefix(query) {
                first.append(command)
            } else if command.key.contains(query) {
                rest.append(command)
            }
        }
        return first + rest
    }
}
