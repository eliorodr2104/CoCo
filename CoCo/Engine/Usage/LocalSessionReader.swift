#if os(macOS)
import Foundation

/// Counts the turns a person had with Claude and Codex outside CoCo, from the session files those tools
/// keep on this Mac. It opens them read-only and takes only when a turn began and which model it asked.
///
/// CoCo runs both tools headless and they write its turns to these same files. Headless sessions are
/// therefore left out, and so is any session CoCo still knows by name, whatever it says of itself.
nonisolated struct LocalSessionReader: Sendable {

    private struct ClaudeLine: Decodable {

        struct Message: Decodable {
            let model: String?
        }

        let uuid            : String?
        let sessionId       : String?
        let timestamp       : String?
        let entrypoint      : String?
        let promptSource    : String?
        let isMeta          : Bool?
        let isSidechain     : Bool?
        let isCompactSummary: Bool?
        let message         : Message?
    }

    private struct CodexLine: Decodable {

        /// Only whether it is an object, which is how a subagent's session tells its parent.
        struct Source: Decodable {

            let isPlain: Bool

            init(from decoder: any Decoder) throws {
                isPlain = (try? decoder.singleValueContainer().decode(String.self)) != nil
            }
        }

        struct Payload: Decodable {
            let id        : String?
            let originator: String?
            let source    : Source?
            let turnID    : String?
            let model     : String?

            private enum CodingKeys: String, CodingKey {

                case id
                case originator
                case source
                case turnID = "turn_id"
                case model
            }
        }

        let timestamp: String?
        let payload  : Payload?
    }

    let claudeRoot: URL
    let codexRoots: [URL]

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        claudeRoot = home.appending(path: ".claude/projects")
        codexRoots = ["sessions", "archived_sessions"].map { home.appending(path: ".codex/\($0)") }
    }

    /// Daily counts since `start`, leaving out the sessions in `known`.
    @concurrent
    func days(
        since start    : Date,
        excluding known: Set<String>
    ) async throws(CancellationError) -> [UsageDay] {
        var tally = Tally()
        // A resumed or forked session repeats the turns before it, so each one counts once.
        var seen  = Set<String>()
        for file in Self.sessions(in: [claudeRoot], since: start) {
            try Self.checkCancellation()
            Self.readClaude(file, since: start, excluding: known, seen: &seen, into: &tally)
        }
        for file in Self.sessions(in: codexRoots, since: start) {
            try Self.checkCancellation()
            Self.readCodex(file, since: start, excluding: known, seen: &seen, into: &tally)
        }
        return tally.days.values.sorted { ($0.day, $0.provider, $0.model ?? "") < ($1.day, $1.provider, $1.model ?? "") }
    }

    private struct Tally {

        var days: [[String]: UsageDay] = [:]

        mutating func add(_ date: Date, _ provider: ModelProvider, _ model: String?) {
            let day = UsageLedger.day(of: date)
            days[[day, provider.rawValue, model ?? ""], default: UsageDay(day: day, provider: provider, model: model)]
                .turns += 1
        }
    }

    private static func checkCancellation() throws(CancellationError) {
        if Task.isCancelled {
            throw CancellationError()
        }
    }

    /// Session files touched since `start`. Claude keeps its subagents' in folders of their own.
    private static func sessions(in roots: [URL], since start: Date) -> [URL] {
        roots.flatMap { root -> [URL] in
            let files = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey]
            )
            return (files?.compactMap { $0 as? URL } ?? []).filter { file in
                guard file.pathExtension == "jsonl", !file.pathComponents.contains("subagents"),
                      let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                      values.isRegularFile == true else { return false }

                return (values.contentModificationDate ?? .distantPast) >= start
            }
        }
    }

    private static func readClaude(
        _ file         : URL,
        since start    : Date,
        excluding known: Set<String>,
        seen           : inout Set<String>,
        into tally     : inout Tally
    ) {
        let decoder = JSONDecoder()
        // The model is in the first answer, so a turn is counted when that comes or the next one starts.
        var waiting: Date?

        forEachLine(of: file) { line in
            if line.contains(#""type":"user""#) {
                guard !line.contains(#""toolUseResult""#), !line.contains(#""type":"tool_result""#),
                      !line.contains(#""content":"<command-"#), !line.contains(#""content":"<local-command-"#),
                      let entry = line.decoded(ClaudeLine.self, by: decoder),
                      entry.isMeta != true, entry.isSidechain != true, entry.isCompactSummary != true,
                      entry.promptSource != "system",
                      let entrypoint = entry.entrypoint, !entrypoint.hasPrefix("sdk"),
                      let session = entry.sessionId, !known.contains(session),
                      let id = entry.uuid, let date = entry.timestamp.flatMap(Self.date), date >= start,
                      seen.insert(id).inserted else { return }

                if let waiting {
                    tally.add(waiting, .claudeCode, nil)
                }
                waiting = date
            } else if let date = waiting, line.contains(#""type":"assistant""#),
                      let model = line.decoded(ClaudeLine.self, by: decoder)?.message?.model {
                tally.add(date, .claudeCode, model.hasPrefix("<") ? nil : model)
                waiting = nil
            }
        }
        if let waiting {
            tally.add(waiting, .claudeCode, nil)
        }
    }

    private static func readCodex(
        _ file         : URL,
        since start    : Date,
        excluding known: Set<String>,
        seen           : inout Set<String>,
        into tally     : inout Tally
    ) {
        let decoder = JSONDecoder()
        var isCounted: Bool?

        forEachLine(of: file) { line in
            if isCounted == nil, line.contains(#""type":"session_meta""#) {
                let session = line.decoded(CodexLine.self, by: decoder)?.payload
                isCounted = session.map { session in
                    session.source?.isPlain == true
                        && !["codex_exec", "coco"].contains(session.originator?.lowercased() ?? "")
                        && !known.contains(session.id ?? "")
                } ?? false
            } else if isCounted == true, line.contains(#""type":"turn_context""#),
                      let entry = line.decoded(CodexLine.self, by: decoder),
                      let id = entry.payload?.turnID, let date = entry.timestamp.flatMap(Self.date), date >= start,
                      seen.insert(id).inserted {
                tally.add(date, .codex, entry.payload?.model)
            }
        }
    }

    private static func date(_ text: String) -> Date? {
        try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    // MARK: - Lines

    /// One line of a mapped file. Most are long and of no interest, so they are searched before being decoded.
    private struct Line {

        let bytes: UnsafeRawBufferPointer

        func contains(_ text: StaticString) -> Bool {
            memmem(bytes.baseAddress, bytes.count, text.utf8Start, text.utf8CodeUnitCount) != nil
        }

        func decoded<Value: Decodable>(_ type: Value.Type, by decoder: JSONDecoder) -> Value? {
            try? decoder.decode(type, from: Data(bytes))
        }
    }

    private static func forEachLine(of file: URL, _ body: (Line) -> Void) {
        guard let data = try? Data(contentsOf: file, options: .alwaysMapped) else { return }

        data.withUnsafeBytes { bytes in
            var start = 0
            while start < bytes.count, let base = bytes.baseAddress {
                let end = memchr(base + start, 0x0A, bytes.count - start).map { base.distance(to: $0) } ?? bytes.count
                if end > start {
                    autoreleasepool {
                        body(Line(bytes: UnsafeRawBufferPointer(rebasing: bytes[start..<end])))
                    }
                }
                start = end + 1
            }
        }
    }
}
#endif
