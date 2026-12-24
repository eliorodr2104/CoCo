#if os(macOS)
import Foundation

/// Reads how full a Codex thread's context is from the session file Codex keeps of it, which `codex exec` does
/// not say itself.
///
/// It only opens, read-only, the file of a thread CoCo started, and only takes counts from it: never a message,
/// a title or a path. Each call reads what was written since the last one.
actor CodexContextReader {

    private struct Line: Decodable {

        struct Payload: Decodable {
            let info: Info?
        }

        struct Info: Decodable {
            let last  : Count?
            let window: Int?

            private enum CodingKeys: String, CodingKey {

                case last   = "last_token_usage"
                case window = "model_context_window"
            }
        }

        struct Count: Decodable {
            let total: Int

            private enum CodingKeys: String, CodingKey {

                case total = "total_tokens"
            }
        }

        let payload: Payload?
    }

    private struct Place {
        let file        : URL
        var offset      : UInt64
        /// It compacted since the last count that was given.
        var wasCompacted = false
    }

    /// The most of one turn that is read; what matters is at its end.
    private static let maximumBytes: UInt64 = 8 * 1024 * 1024

    private let root: URL
    private var places: [String: Place] = [:]
    /// Threads that were looked for in every folder and are in none, which is only done once.
    private var missing: Set<String> = []

    init(root: URL) {
        self.root = root
    }

    /// Where Codex keeps its sessions when it runs with `environment`.
    init(environment: [String: String]) {
        let home = environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : URL(filePath: ($0 as NSString).expandingTildeInPath) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex")
        self.init(root: home.appending(path: "sessions"))
    }

    /// What `threadID` wrote about its context since the last call; nil when it wrote nothing.
    func context(of threadID: String, now: Date = .now) -> TurnUsage? {
        guard var place = places[threadID] ?? find(threadID, now: now).map({ Place(file: $0, offset: 0) }),
              let handle = try? FileHandle(forReadingFrom: place.file) else { return nil }
        defer { try? handle.close() }

        guard let end = try? handle.seekToEnd() else { return nil }
        // A file that shrank was written anew.
        let start = max(end < place.offset ? 0 : place.offset, end > Self.maximumBytes ? end - Self.maximumBytes : 0)
        guard (try? handle.seek(toOffset: start)) != nil, let data = try? handle.readToEnd() else { return nil }

        // A last line still being written is read whole next time.
        let whole = data.lastIndex(of: 0x0A).map { data[...$0] } ?? data[data.startIndex..<data.startIndex]
        place.offset     = start + UInt64(whole.count)
        let usage        = Self.usage(in: whole, wasCompacted: &place.wasCompacted)
        places[threadID] = place
        return usage
    }

    /// `wasCompacted` is what no count has told yet, before and after `data`.
    private static func usage(
        in data     : Data,
        wasCompacted: inout Bool
    ) -> TurnUsage? {
        let counts    = Data(#""type":"token_count""#.utf8)
        let compacted = Data(#""type":"compacted""#.utf8)
        let decoder   = JSONDecoder()
        var usage: TurnUsage?

        for line in data.split(separator: 0x0A) {
            // The kind of a line comes before what it holds.
            let head = line.prefix(200)
            if head.range(of: compacted) != nil {
                wasCompacted = true
            } else if head.range(of: counts) != nil,
                      let info = (try? decoder.decode(Line.self, from: line))?.payload?.info,
                      let total = info.last?.total, total >= 0 {
                let before = usage?.wasCompacted ?? false
                usage = TurnUsage(contextTokens: total, contextWindow: info.window.flatMap { $0 > 0 ? $0 : nil })
                usage?.wasCompacted = before || wasCompacted
                wasCompacted = false
            }
        }
        return usage
    }

    /// Codex files a session under the day it began: a thread CoCo has just started is under today or, around
    /// midnight, a day beside it. One that goes on from an earlier day is looked for back from the last folder.
    private func find(_ threadID: String, now: Date) -> URL? {
        guard UUID(uuidString: threadID) != nil else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        for ago in [0, -1, 1] {
            guard let date = calendar.date(byAdding: .day, value: ago, to: now) else { continue }

            let parts  = calendar.dateComponents([.year, .month, .day], from: date)
            let folder = [(parts.year ?? 0, 4), (parts.month ?? 0, 2), (parts.day ?? 0, 2)].reduce(root) { folder, part in
                folder.appending(path: part.0.formatted(.number.grouping(.never).precision(.integerLength(part.1...))))
            }
            if let file = Self.file(of: threadID, in: folder) { return file }
        }
        guard !missing.contains(threadID) else { return nil }

        for year in Self.folders(in: root) {
            for month in Self.folders(in: year) {
                for day in Self.folders(in: month) {
                    if let file = Self.file(of: threadID, in: day) { return file }
                }
            }
        }
        missing.insert(threadID)
        return nil
    }

    private static func file(of threadID: String, in folder: URL) -> URL? {
        contents(of: folder).first { $0.lastPathComponent.hasSuffix("\(threadID).jsonl") }
    }

    /// The years, months or days in `folder`, the last first.
    private static func folders(in folder: URL) -> [URL] {
        contents(of: folder)
            .filter { Int($0.lastPathComponent) != nil }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
}
#endif
