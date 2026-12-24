import Foundation

/// The changed lines of one file, as a patch gives them.
nonisolated struct GitFilePatch: Sendable, Equatable {

    struct Line: Sendable, Equatable, Identifiable {

        enum Kind: Sendable, Equatable {
            case context
            case addition
            case deletion
            /// Where the next lines are from; `text` is what Git says encloses them.
            case hunk
        }

        let id    : Int
        let kind  : Kind
        /// Without the sign Git puts before it.
        let text  : String
        /// Its number in the file as it is now, or as it was for a line that is gone.
        let number: Int?
    }

    let lines: [Line]
    /// How many more lines the file has, which were never made into any.
    let leftOver: Int
    /// Tells one state of those from another.
    private let leftOverPrint: Int

    init(lines: [Line]) {
        self.lines    = lines
        leftOver      = 0
        leftOverPrint = 0
    }

    /// A file Git does not know yet, all of it new: its first `limit` lines, and a count of the others.
    init(newFile text: String, limit: Int = .max) {
        // By bytes, as below.
        var words = text.utf8.split(separator: 0x0A, maxSplits: limit, omittingEmptySubsequences: false)
        let rest  = words.count > limit ? words.removeLast() : nil
        if rest == nil, words.last?.isEmpty == true { words.removeLast() }
        // The last one may have no line end.
        leftOver      = rest.map { rest in rest.count { $0 == 0x0A } + (rest.isEmpty || rest.last == 0x0A ? 0 : 1) } ?? 0
        leftOverPrint = rest.map { Substring($0).hashValue } ?? 0
        lines = words.enumerated().map { Line(id: $0.offset, kind: .addition, text: String(Substring($0.element)), number: $0.offset + 1) }
    }

    /// The lines that go together, with nothing left out between them.
    var hunks: [ArraySlice<Line>] {
        lines.split { $0.kind == .hunk }
    }

    /// Tells one state of each hunk from another, for as long as the app runs. Lines that only moved are the same.
    var fingerprints: [Int] {
        var seen: [Int: Int] = [:]
        return hunks.map { hunk in
            var hasher = Hasher()
            for line in hunk {
                hasher.combine(line.kind)
                hasher.combine(line.text)
            }
            hasher.combine(leftOverPrint)
            // Two that say the same are still two.
            var again = hasher
            let print = hasher.finalize()
            let count = seen[print, default: 0]
            seen[print] = count + 1
            again.combine(count)
            return again.finalize()
        }
    }

    /// The files of a whole `git diff`, by the path they have now. A file with no lines to show, as a picture or a
    /// bare rename, is not in it.
    static func files(in patch: String) -> [String: GitFilePatch] {
        var files: [String: GitFilePatch] = [:]
        var path : String?
        var lines: [Line] = []
        var old  = 0
        var new  = 0

        func close() {
            if let path, !lines.isEmpty { files[path] = GitFilePatch(lines: lines) }
            path  = nil
            lines = []
        }

        // By bytes: to Swift "\r\n" is one character, and no line end.
        for bytes in patch.utf8.split(separator: 0x0A, omittingEmptySubsequences: false) {
            let line = String(Substring(bytes))
            if line.hasPrefix("diff --git ") {
                close()
            } else if line.hasPrefix("@@"), let hunk = line.firstMatch(of: /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@ ?(.*)/) {
                old = Int(hunk.1) ?? 0
                new = Int(hunk.2) ?? 0
                lines.append(Line(id: lines.count, kind: .hunk, text: String(hunk.3), number: nil))
            } else if lines.isEmpty {
                // Still before the first hunk. A deleted file has only its old name.
                if line.hasPrefix("--- ") || line.hasPrefix("+++ "), let named = Self.path(in: String(line.dropFirst(4))) {
                    path = named
                }
            } else if let sign = line.first {
                let text = String(line.dropFirst())
                switch sign {
                case "+":
                    lines.append(Line(id: lines.count, kind: .addition, text: text, number: new))
                    new += 1
                case "-":
                    lines.append(Line(id: lines.count, kind: .deletion, text: text, number: old))
                    old += 1
                case " ":
                    lines.append(Line(id: lines.count, kind: .context, text: text, number: new))
                    old += 1
                    new += 1
                default:
                    // "\ No newline at end of file"
                    break
                }
            }
        }
        close()
        return files
    }

    /// The last file of a patch that was cut, which may have lost some of its lines.
    static func lastPath(in patch: String) -> String? {
        let start = patch.range(of: "\ndiff --git ", options: [.backwards, .literal])?.lowerBound ?? patch.startIndex
        return files(in: String(patch[start...])).keys.first
    }

    /// `a/name` or `b/name` as a header has it: quoted as in C when it has odd characters, followed by a tab when it
    /// has spaces. Nil for `/dev/null`.
    private static func path(in header: String) -> String? {
        var name = header
        if name.hasSuffix("\t") { name.removeLast() }
        if name.hasPrefix("\""), name.hasSuffix("\""), name.count > 1 {
            name = unquoted(name.dropFirst().dropLast())
        }
        guard name.hasPrefix("a/") || name.hasPrefix("b/") else { return nil }

        return String(name.dropFirst(2))
    }

    private static func unquoted(_ text: Substring) -> String {
        let escapes: [UInt8: UInt8] = [
            UInt8(ascii: "n"): 0x0A, UInt8(ascii: "t"): 0x09, UInt8(ascii: "r"): 0x0D, UInt8(ascii: "a"): 0x07,
            UInt8(ascii: "b"): 0x08, UInt8(ascii: "f"): 0x0C, UInt8(ascii: "v"): 0x0B,
        ]
        var bytes: [UInt8] = []
        var rest = Array(text.utf8)[...]
        while let byte = rest.popFirst() {
            guard byte == UInt8(ascii: "\\"), let next = rest.first else {
                bytes.append(byte)
                continue
            }
            let digits = rest.prefix(3)
            if digits.count == 3, let value = UInt8(String(decoding: digits, as: UTF8.self), radix: 8) {
                bytes.append(value)
                rest = rest.dropFirst(3)
            } else {
                bytes.append(escapes[next] ?? next)
                rest = rest.dropFirst()
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
