import Foundation

/// Snapshot or incremental update describing one tool call emitted by an ACP agent.
nonisolated struct ProviderToolCallUpdate: Sendable, Hashable {

    enum Kind: String, Sendable, Hashable, Codable {
        case read
        case edit
        case delete
        case move
        case search
        case execute
        case think
        case fetch
        case other
    }

    enum Status: String, Sendable, Hashable, Codable {
        case pending
        case inProgress = "in_progress"
        case completed
        case failed
    }

    let toolCallID: String
    let title     : String?
    let kind      : Kind?
    let status    : Status?
    let locations : [String]
    /// What the tool printed, and how its command ended, when the agent says.
    let output    : String?
    let exitCode  : Int?
    /// The command it runs, where it runs it, and the address it reaches, when the agent says.
    let command   : String?
    let directory : String?
    let address   : String?
    /// What it changed in files, as `ToolDiff` writes it.
    let diff      : String?

    init(
        toolCallID: String,
        title     : String? = nil,
        kind      : Kind? = nil,
        status    : Status? = nil,
        locations : [String] = [],
        output    : String? = nil,
        exitCode  : Int? = nil,
        command   : String? = nil,
        directory : String? = nil,
        address   : String? = nil,
        diff      : String? = nil
    ) {
        self.toolCallID = toolCallID
        self.title      = title
        self.kind       = kind
        self.status     = status
        self.locations  = locations
        self.output     = output
        self.exitCode   = exitCode
        self.command    = command
        self.directory  = directory
        self.address    = address
        self.diff       = diff
    }

    init?(json: JSONValue) {
        guard let id = json["toolCallId"]?.stringValue else { return nil }

        let kind   = json["kind"]?.stringValue.flatMap(Kind.init(rawValue:))
        let status = json["status"]?.stringValue.flatMap(Status.init(rawValue:))
        let input  = json["rawInput"]
        let paths  = json["locations"]?.arrayValue?.compactMap { entry in
            entry["path"]?.stringValue
        } ?? []
        self.init(
            toolCallID: id,
            title     : json["title"]?.stringValue,
            kind      : kind,
            status    : status,
            locations : paths,
            output    : Self.text(of: json["rawOutput"]) ?? Self.text(of: json["content"]),
            exitCode  : json["rawOutput"]?["exit_code"]?.intValue ?? json["rawOutput"]?["exitCode"]?.intValue,
            command   : Self.command(in: input),
            directory : input?["cwd"]?.stringValue ?? input?["workdir"]?.stringValue,
            address   : input?["url"]?.stringValue,
            diff      : ToolDiff.patch(acpContent: json["content"])
        )
    }

    /// This update over what the same call said before: agents only repeat what changed.
    func merged(into known: ProviderToolCallUpdate?) -> ProviderToolCallUpdate {
        guard let known else { return self }

        return ProviderToolCallUpdate(
            toolCallID: toolCallID,
            title     : title ?? known.title,
            kind      : kind ?? known.kind,
            status    : status ?? known.status,
            locations : locations.isEmpty ? known.locations : locations,
            output    : output ?? known.output,
            exitCode  : exitCode ?? known.exitCode,
            command   : command ?? known.command,
            directory : directory ?? known.directory,
            address   : address ?? known.address,
            diff      : diff ?? known.diff
        )
    }

    /// What to call it when somebody has to approve it, also when the agent gave it no title.
    var heading: String {
        if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { return title }
        if let command { return command }

        return switch kind {
        case .other, .think, nil: "Unnamed tool"
        case .some(let kind):     kind.rawValue.capitalized
        }
    }

    /// Everything it acts on that `heading` does not already say, a line each.
    var targetLines: [String] {
        var seen: Set = [heading]
        return ([command, directory.map { "in \($0)" }, address].compactMap(\.self) + locations)
            .filter { seen.insert($0).inserted }
    }

    /// Agents write a command as a line or as its arguments, which are quoted to stay apart.
    private static func command(in input: JSONValue?) -> String? {
        let text: String? = switch input?["command"] {
        case .string(let line):
            line
        case .array(let arguments):
            arguments.map { argument in
                let word = argument.stringValue ?? ""
                return word.wholeMatch(of: /[\w@%+=:,.\/-]+/) != nil
                    ? word
                    : "'\(word.replacingOccurrences(of: "'", with: #"'\''"#))'"
            }
            .joined(separator: " ")
        default:
            nil
        }
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The words in a tool's result, which agents write as a string, as a list of blocks or under a name.
    static func text(of result: JSONValue?) -> String? {
        let text: String? = switch result {
        case .string(let text):
            text
        case .array(let blocks):
            blocks.compactMap { block in
                block["text"]?.stringValue ?? block["content"]?["text"]?.stringValue
            }
            .joined(separator: "\n")
        case .object(let fields):
            ["formatted_output", "aggregated_output", "output"].lazy.compactMap { Self.text(of: fields[$0]) }.first
                ?? [fields["stdout"], fields["stderr"]].compactMap { Self.text(of: $0) }.joined(separator: "\n")
        default:
            nil
        }
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }
}
