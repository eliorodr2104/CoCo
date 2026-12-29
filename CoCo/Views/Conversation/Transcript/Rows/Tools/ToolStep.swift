import Foundation

/// One tool call or thought of a turn, read from the events that reported it: what was done, on what,
/// how it went, how long it took and what it printed.
nonisolated struct ToolStep: Sendable, Hashable {

    enum Kind: Sendable, Hashable, CaseIterable {
        case thought
        case edit
        case read
        case search
        case web
        case command
        case tool
    }

    enum State: Sendable, Hashable {
        case running
        case completed
        case failed
    }

    /// The most lines of output a step shows, so a row's height stays bounded without scrolling inside it.
    static let shownOutputLines = 12
    static let shownLineLength = 400
    /// The line in place of the middle of an output too long to keep.
    static let cutMark = "… the middle of the output is left out …"

    let kind     : Kind
    let target   : String
    let startedAt: Date
    private(set) var state   : State
    private(set) var duration: TimeInterval?
    private(set) var output  : String?
    /// How its command ended, when the agent said.
    private(set) var exitCode: Int?
    /// Whether it runs Git, which has an icon and a view of its own.
    let isGit: Bool
    /// The verb the agent used for a finished step, as in "Created".
    private var verb: String?
    /// The commits it is drawn with, once its line is open.
    var graph: GitGraph?

    init(_ event: ConversationEvent) {
        var text = event.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["…", "..."] where text.hasSuffix(suffix) {
            text = String(text.dropLast(suffix.count))
        }
        for prefix in ["Error:", "Failed:"] where text.hasPrefix(prefix) {
            text = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        }

        let lower = text.lowercased()
        if let match = Self.prefixes.first(where: { lower.hasPrefix($0.text) }), lower.count > match.text.count {
            kind   = match.kind
            verb   = match.isVerb ? text.prefix(match.text.count).trimmingCharacters(in: .whitespaces).capitalized : nil
            target = text.dropFirst(match.text.count).trimmingCharacters(in: .whitespaces)
        } else if Self.shellPrograms.contains(where: lower.hasPrefix) {
            kind   = .command
            target = text
        } else {
            kind   = lower.hasPrefix("web") || lower.hasPrefix("fetch") ? .web : .tool
            target = text.isEmpty ? "tool" : text
        }

        startedAt = event.timestamp
        isGit     = kind == .command && !ShellCommand(target).gitCalls.isEmpty
        var detail = event.detail ?? ""
        if let match = detail.prefixMatch(of: /Exit code (-?\d+)\s*/) {
            exitCode = Int(match.1)
            detail.removeSubrange(match.range)
        }
        output    = detail.isEmpty ? nil : detail
        state     = switch event.type {
        case .toolFailed:                  .failed
        // A thought is reported once, as it starts.
        case .toolStarted where kind != .thought: .running
        default:                           .completed
        }
    }

    /// Adds what `event` reports to `steps`: the end of a call completes the step its start began.
    static func record(_ event: ConversationEvent, in steps: inout [ToolStep]) {
        let step = ToolStep(event)
        guard let index = steps.lastIndex(where: { $0.state == .running && $0.target == step.target }) else {
            steps.append(step)
            return
        }
        steps[index].state  = step.state
        steps[index].output = step.output ?? steps[index].output
        steps[index].exitCode = step.exitCode
        if step.state != .running {
            steps[index].duration = step.startedAt.timeIntervalSince(steps[index].startedAt)
            steps[index].verb     = step.verb ?? steps[index].verb
        }
    }

    /// From the start of the first step to the end of the last one, as far as the events tell.
    static func span(of steps: [ToolStep]) -> TimeInterval? {
        guard let first = steps.first, let last = steps.last else { return nil }
        let span = last.startedAt.addingTimeInterval(last.duration ?? 0).timeIntervalSince(first.startedAt)
        return span > 0 ? span : nil
    }

    /// The step in one line with its whole target, for copying and VoiceOver.
    var line: String { "\(label) \(target)" }

    var label: String { label(isLive: state == .running) }

    func label(isLive: Bool) -> String {
        if state == .failed {
            return switch kind {
            case .thought:    "Thought"
            case .edit:       verb == "Deleted" ? "Delete failed" : verb == "Moved" ? "Move failed" : "Edit failed"
            case .read:       "Read failed"
            case .search:     "Search failed"
            case .command:    "Command failed"
            case .web, .tool: "Failed"
            }
        }
        if isLive {
            return switch kind {
            case .thought:    "Thinking"
            case .edit:       verb == "Deleted" ? "Deleting" : verb == "Moved" ? "Moving" : "Editing"
            case .read:       "Reading"
            case .search:     "Searching"
            case .command:    "Running"
            case .web, .tool: "Using"
            }
        }
        return switch kind {
        case .thought:    "Thought"
        case .edit:       verb ?? "Edited"
        case .read:       verb ?? "Read"
        case .search:     "Searched"
        case .command:    "Ran"
        case .web, .tool: "Used"
        }
    }

    /// The target as a row shows it: file names without their folders, a tool without its server's prefix.
    var name: String {
        switch kind {
        case .edit, .read:
            return target.components(separatedBy: ", ")
                .map { $0.contains(" ") ? $0 : ($0 as NSString).lastPathComponent }
                .joined(separator: ", ")
        case .tool where target.hasPrefix("mcp__"):
            return target.components(separatedBy: "__").last ?? target
        case .command:
            return command.line
        default:
            return target
        }
    }

    /// Where the target is: the end of a file's folder, or the server a tool belongs to.
    var place: String? {
        switch kind {
        case .edit, .read:
            guard !target.contains(", "), !target.contains(" ") else { return nil }
            let folders = (target as NSString).deletingLastPathComponent
                .split(separator: "/")
            guard !folders.isEmpty else { return nil }
            return (folders.count > 3 ? "…/" : "") + folders.suffix(folders.count > 3 ? 2 : 3).joined(separator: "/")
        case .tool where target.hasPrefix("mcp__"):
            return target.components(separatedBy: "__").dropFirst().first
        default:
            return nil
        }
    }

    /// Files and commands are written in the code font, words in the text font.
    var isCode: Bool {
        switch kind {
        case .edit, .read, .search, .command: true
        case .thought, .web, .tool:           false
        }
    }

    var command: ShellCommand { ShellCommand(target) }

    /// A command that does not fit its line, or one with something under it, is written whole in a box of its own.
    var showsCommandInBox: Bool {
        kind == .command && (output != nil || state == .failed || target.count > 52 || target.contains("\n"))
    }

    var hasBox: Bool { showsCommandInBox || output != nil || state == .failed || graph != nil }

    /// What a Git command that went well printed, when it can be shown as more than words.
    var report: GitReport? {
        guard isGit, state == .completed, let output, !output.contains(Self.cutMark) else { return nil }

        return GitReport(command: command, output: output)
    }

    /// What it changed in files, when the agent said.
    var diff: ToolDiff? {
        guard kind != .command, state == .completed else { return nil }

        return output.flatMap(ToolDiff.init)
    }

    var failure: ToolFailure? {
        state == .failed ? ToolFailure(exitCode: exitCode, output: output) : nil
    }

    /// All that is known of what went wrong, as the tool said it.
    var failureText: String? {
        let text = [exitCode.map { "Exit code \($0)" }, output].compactMap(\.self).joined(separator: "\n")
        return text.isEmpty ? nil : text
    }

    /// The end of the output, where a command says how it went.
    var shownOutput: String? {
        guard let output else { return nil }
        let lines = output.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.count > Self.shownLineLength ? $0.prefix(Self.shownLineLength) + "…" : String($0) }
        let hidden = lines.count - Self.shownOutputLines
        guard hidden > 0 else { return lines.joined(separator: "\n") }
        return "… \(hidden) earlier \(hidden == 1 ? "line" : "lines")\n"
            + lines.suffix(Self.shownOutputLines).joined(separator: "\n")
    }

    /// What its box holds, all of it: the command and everything it printed.
    var boxText: String {
        [showsCommandInBox ? target : nil, failureText].compactMap(\.self).joined(separator: "\n")
    }

    var symbolName: String { isGit ? Self.gitSymbolName : Self.symbolName(of: kind) }

    static let gitSymbolName = "arrow.triangle.branch"

    static func symbolName(of kind: Kind) -> String {
        switch kind {
        case .thought: "brain"
        case .edit:    "pencil.line"
        case .read:    "doc.text"
        case .search:  "magnifyingglass"
        case .web:     "globe"
        case .command: "terminal"
        case .tool:    "puzzlepiece.extension"
        }
    }

    static func copyText(
        of steps  : [ToolStep],
        isExpanded: Bool,
        ending    : TranscriptItem.TurnEnding?
    ) -> String {
        isExpanded
            ? steps.map(\.line).joined(separator: "\n")
            : TranscriptWording.toolSummary(steps, ending: ending)
    }

    private static let prefixes: [(text: String, kind: Kind, isVerb: Bool)] = [
        ("initial thought ", .thought, false), ("thought:", .thought, false),
        ("thinking:", .thought, false), ("reasoning:", .thought, false),
        ("edited ", .edit, true), ("changed ", .edit, true), ("created ", .edit, true),
        ("wrote ", .edit, true), ("updated ", .edit, true), ("deleted ", .edit, true),
        ("moved ", .edit, true),
        ("editing ", .edit, false), ("changing ", .edit, false),
        ("read ", .read, true), ("viewed ", .read, true), ("opened ", .read, true),
        ("listed ", .read, true), ("inspected ", .read, true),
        ("reading ", .read, false), ("inspecting ", .read, false),
        ("searched ", .search, true), ("searching ", .search, false),
        ("ran ", .command, true), ("running ", .command, false),
        ("command:", .command, false), ("$ ", .command, false),
    ]

    private static let shellPrograms = ["mkdir ", "xcodebuild ", "git ", "swift ", "npm "]
}
