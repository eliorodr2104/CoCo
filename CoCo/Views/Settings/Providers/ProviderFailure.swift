#if os(macOS)
import Foundation

/// What went wrong with a tool, on one line. npm and the agents answer with codes, stack traces and JSON: the reason is
/// read out of that, and the rest is kept for whoever wants to see it.
nonisolated struct ProviderFailure: Sendable, Equatable {

    let line  : String
    /// All that was said, when that is more than the line tells.
    let output: String?

    /// Longer than this, only the first sentence is told.
    private static let lineLength = 90
    /// As much as is read: an agent may have said a lot before it ended.
    private static let readLength = 4000

    init(_ message: String) {
        // Without the colours a terminal would show.
        let whole = Self.end(of: message).replacing(/\u{1B}\[[0-9;?]*[A-Za-z]/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let line  = Self.known(in: whole) ?? Self.reason(in: whole) ?? "It did not answer"
        self.line = line
        output    = whole.isEmpty || whole == line || whole == line + "." ? nil : whole
    }

    /// The end of what was said, where the reason is, from the start of a line on.
    private static func end(of message: String) -> Substring {
        let end = message.suffix(readLength)
        guard end.startIndex > message.startIndex, let line = end.firstIndex(where: \.isNewline) else { return end }
        return end[line...]
    }

    /// What is told by a code, in words.
    private static func known(in text: String) -> String? {
        if let code = text.firstMatch(of: /npm (?:error|ERR!) code (\w+)/)?.1 {
            switch code {
            case "EACCES", "EPERM":                     return "npm can’t write to its global folder"
            case "E404", "ETARGET", "ENOVERSIONS":      return "npm doesn’t have this version of the adapter"
            case "E401", "E403", "ENEEDAUTH":           return "npm’s registry refused access"
            case "EBADENGINE":                          return "The adapter needs another version of Node.js"
            case "ENOSPC":                              return "There is no space left on this disk"
            case "EEXIST":                              return "A file in npm’s global folder is in the way"
            case _ where code.contains("CERT"):         return "npm doesn’t trust the registry’s certificate"
            case _ where isNetwork(code):               return "npm’s registry can’t be reached"
            default:                                    return nil
            }
        }
        if text.contains(/env: node: No such file|node: command not found/) { return "Node.js was not found on this Mac" }
        if text.contains(/ERR_MODULE_NOT_FOUND|Cannot find (?:module|package)\b/) { return "Its installation is incomplete. Install it again" }
        if let code = text.firstMatch(of: /\bE[A-Z_]{5,}\b/)?.0, isNetwork(code) { return "The server can’t be reached" }
        return nil
    }

    private static func isNetwork(_ code: Substring) -> Bool {
        [
            "ENOTFOUND", "EAI_AGAIN", "ECONNREFUSED", "ECONNRESET", "ETIMEDOUT", "EHOSTUNREACH", "ENETUNREACH", "ERR_SOCKET_TIMEOUT",
        ].contains(code)
    }

    /// The words that tell it best, out of all that was printed.
    private static func reason(in text: String) -> String? {
        if let told = message(inJSON: text) { return told.isEmpty ? nil : short(told) }

        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains(noise) }
        // Where a program ended for an error, what it is comes after the code it happened in.
        let line = lines.first { $0.contains(/^(?:npm (?:error|ERR!) )?(?:Uncaught )?\w*(?:Error|Exception)\b[^:]*: ./) } ?? lines.first
        return line.map { line in
            let told = line.replacing(prefix, with: "")
            // It began in the middle of the line. One that did not may begin with the name of a tool.
            return short(told == line ? line : told.prefix(1).uppercased() + told.dropFirst())
        }
    }

    /// Where it happened, and what npm says around the reason.
    private static var noise: Regex<Substring> {
        /^(?:at |\^+$|throw |node:|file:\/\/|Node\.js v|Require stack|- \/|[{}\[\]]+[,;]?$|npm (?:warn|notice)|npm (?:error|ERR!) (?:code|errno|syscall|path|dest|command|cwd|signal|A complete log)\b)/
    }

    private static var prefix: Regex<Substring> {
        /^(?:npm (?:error|ERR!) )?(?:Uncaught )?(?:\w*(?:Error|Exception)\b[^:]*: |(?:error|fatal): )?/
    }

    /// The message of an error a server or an agent sent as JSON.
    private static func message(inJSON text: String) -> String? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let answer = try? JSONSerialization.jsonObject(with: Data(text[start...end].utf8)) as? [String: Any] else { return nil }

        let error = answer["error"] as? [String: Any] ?? answer
        return error["message"] as? String ?? answer["error"] as? String
    }

    private static func short(_ text: String) -> String {
        var line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if line.count > lineLength, let end = line.firstRange(of: ". ") {
            line = String(line[..<end.lowerBound])
        }
        if line.hasSuffix("."), !line.dropLast().contains(". ") {
            line.removeLast()
        }
        return line
    }
}
#endif
