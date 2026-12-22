import Foundation

/// Byte-accurate NUL-delimited parser for Git porcelain and diff output (`COCO-014`).
///
/// Splits records on raw `0x00` bytes before decoding display strings so filenames containing
/// spaces, tabs, quotes, or Unicode survive intact.
nonisolated enum GitOutputParser: Sendable {

    nonisolated struct StatusSnapshot: Sendable, Equatable {
        let branchName: String?
        let headCommit: String?
        let isDetached: Bool
        let isUnborn: Bool
        let entries: [StatusEntry]
    }

    nonisolated struct StatusEntry: Sendable, Equatable {
        let indexCode: UInt8
        let worktreeCode: UInt8
        let path: String
        let oldPath: String?
        let isUntracked: Bool
        let isConflicted: Bool
        let isRenamed: Bool
    }

    nonisolated struct NumstatEntry: Sendable, Equatable {
        let path: String
        let oldPath: String?
        let additions: Int?
        let deletions: Int?
        let isBinary: Bool
    }

    nonisolated struct NameStatusEntry: Sendable, Equatable {
        let status: GitFileChange.Status
        let path: String
        let oldPath: String?
    }

    private static let nulByte: UInt8 = 0x00
    private static let spaceByte: UInt8 = 0x20
    private static let tabByte: UInt8 = 0x09
    private static let dashByte: UInt8 = 0x2D
    private static let dotByte: UInt8 = 0x2E

    private static let branchOIDPrefix = Array("# branch.oid ".utf8)
    private static let branchHeadPrefix = Array("# branch.head ".utf8)
    private static let worktreePrefix = Array("worktree ".utf8)
    private static let headPrefix = Array("HEAD ".utf8)
    private static let branchRefPrefix = Array("branch ".utf8)
    private static let lockedPrefix = Array("locked".utf8)
    private static let bareBytes = Array("bare".utf8)
    private static let detachedBytes = Array("detached".utf8)
    private static let refsHeadsPrefix = "refs/heads/"

    /// Parses `git status --porcelain=v2 -z --branch`.
    static func parseStatus(data: Data) -> StatusSnapshot {
        let tokens = splitOnNul(data)
        var branchName: String?
        var headCommit: String?
        var isDetached = false
        var isUnborn = false
        var entries: [StatusEntry] = []

        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            index += 1

            guard let first = token.first else { continue }

            switch first {
            case UInt8(ascii: "#"):
                if let value = stripPrefix(token, prefix: branchOIDPrefix) {
                    let oid = decodeUTF8(value)
                    if oid == "(initial)" {
                        isUnborn = true
                        headCommit = nil
                    } else if !oid.isEmpty {
                        headCommit = oid
                    }
                } else if let value = stripPrefix(token, prefix: branchHeadPrefix) {
                    let head = decodeUTF8(value)
                    if head == "(detached)" {
                        isDetached = true
                        branchName = nil
                    } else if !head.isEmpty {
                        branchName = head
                    }
                }

            case UInt8(ascii: "1"):
                // 1 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <path>
                guard let pathBytes = sliceAfterSpaces(token, count: 8),
                      token.count > 3 else {
                    continue
                }
                entries.append(
                    StatusEntry(
                        indexCode: token[token.index(token.startIndex, offsetBy: 2)],
                        worktreeCode: token[token.index(token.startIndex, offsetBy: 3)],
                        path: decodeUTF8(pathBytes),
                        oldPath: nil,
                        isUntracked: false,
                        isConflicted: false,
                        isRenamed: false
                    )
                )

            case UInt8(ascii: "2"):
                // 2 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <X><score> <path>\0<origPath>
                guard let pathBytes = sliceAfterSpaces(token, count: 9),
                      token.count > 3 else {
                    continue
                }
                let oldPathBytes: Data.SubSequence? = index < tokens.count ? tokens[index] : nil
                if oldPathBytes != nil {
                    index += 1
                }
                entries.append(
                    StatusEntry(
                        indexCode: token[token.index(token.startIndex, offsetBy: 2)],
                        worktreeCode: token[token.index(token.startIndex, offsetBy: 3)],
                        path: decodeUTF8(pathBytes),
                        oldPath: oldPathBytes.map(decodeUTF8),
                        isUntracked: false,
                        isConflicted: false,
                        isRenamed: true
                    )
                )

            case UInt8(ascii: "u"):
                // u <XY> <sub> <m1> <m2> <m3> <mW> <h1> <h2> <h3> <path>
                guard let pathBytes = sliceAfterSpaces(token, count: 10),
                      token.count > 3 else {
                    continue
                }
                entries.append(
                    StatusEntry(
                        indexCode: token[token.index(token.startIndex, offsetBy: 2)],
                        worktreeCode: token[token.index(token.startIndex, offsetBy: 3)],
                        path: decodeUTF8(pathBytes),
                        oldPath: nil,
                        isUntracked: false,
                        isConflicted: true,
                        isRenamed: false
                    )
                )

            case UInt8(ascii: "?"):
                // ? <path>
                guard let pathBytes = sliceAfterSpaces(token, count: 1) else {
                    continue
                }
                entries.append(
                    StatusEntry(
                        indexCode: dotByte,
                        worktreeCode: UInt8(ascii: "?"),
                        path: decodeUTF8(pathBytes),
                        oldPath: nil,
                        isUntracked: true,
                        isConflicted: false,
                        isRenamed: false
                    )
                )

            default:
                continue
            }
        }

        return StatusSnapshot(
            branchName: branchName,
            headCommit: headCommit,
            isDetached: isDetached,
            isUnborn: isUnborn,
            entries: entries
        )
    }

    /// Parses `git diff --numstat -z`.
    static func parseNumstat(data: Data) -> [NumstatEntry] {
        let tokens = splitOnNul(data)
        var entries: [NumstatEntry] = []

        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            index += 1

            guard !token.isEmpty else { continue }
            guard let firstTab = token.firstIndex(of: tabByte) else { continue }
            let afterFirstTab = token.index(after: firstTab)
            guard afterFirstTab < token.endIndex,
                  let secondTab = token[afterFirstTab...].firstIndex(of: tabByte) else {
                continue
            }

            let addedBytes = token[token.startIndex..<firstTab]
            let deletedBytes = token[afterFirstTab..<secondTab]
            let pathBytes = token[token.index(after: secondTab)..<token.endIndex]

            let isBinary = isSingleByte(addedBytes, dashByte) || isSingleByte(deletedBytes, dashByte)
            let additions = isBinary ? nil : parseASCIIInt(addedBytes)
            let deletions = isBinary ? nil : parseASCIIInt(deletedBytes)

            if pathBytes.isEmpty {
                // Rename/copy format: "<added>\t<deleted>\t\0<oldPath>\0<newPath>\0"
                guard index + 1 < tokens.count else { break }
                let oldPath = decodeUTF8(tokens[index])
                let newPath = decodeUTF8(tokens[index + 1])
                index += 2
                entries.append(
                    NumstatEntry(
                        path: newPath,
                        oldPath: oldPath,
                        additions: additions,
                        deletions: deletions,
                        isBinary: isBinary
                    )
                )
            } else {
                entries.append(
                    NumstatEntry(
                        path: decodeUTF8(pathBytes),
                        oldPath: nil,
                        additions: additions,
                        deletions: deletions,
                        isBinary: isBinary
                    )
                )
            }
        }

        return entries
    }

    /// Parses `git diff --name-status -z`.
    static func parseNameStatus(data: Data) -> [NameStatusEntry] {
        let tokens = splitOnNul(data)
        var entries: [NameStatusEntry] = []

        var index = 0
        while index < tokens.count {
            let statusToken = tokens[index]
            index += 1
            guard let code = statusToken.first else { continue }

            if code == UInt8(ascii: "R") || code == UInt8(ascii: "C") {
                guard index + 1 < tokens.count else { break }
                let oldPath = decodeUTF8(tokens[index])
                let newPath = decodeUTF8(tokens[index + 1])
                index += 2
                entries.append(
                    NameStatusEntry(
                        status: .renamed,
                        path: newPath,
                        oldPath: oldPath
                    )
                )
            } else {
                guard index < tokens.count else { break }
                let path = decodeUTF8(tokens[index])
                index += 1
                entries.append(
                    NameStatusEntry(
                        status: statusFromCode(code),
                        path: path,
                        oldPath: nil
                    )
                )
            }
        }

        return entries
    }

    /// Parses `git worktree list --porcelain -z`.
    static func parseWorktrees(data: Data) -> [GitWorktree] {
        let tokens = splitOnNul(data)
        var worktrees: [GitWorktree] = []

        var currentPath: URL?
        var currentHead: String?
        var currentBranch: String?
        var isLocked = false
        var isBare = false

        func flushCurrent() {
            guard let path = currentPath else { return }
            worktrees.append(
                GitWorktree(
                    path: path,
                    branchName: currentBranch,
                    headCommit: currentHead,
                    isLocked: isLocked,
                    isBare: isBare,
                    isPrimary: worktrees.isEmpty
                )
            )
            currentPath = nil
            currentHead = nil
            currentBranch = nil
            isLocked = false
            isBare = false
        }

        for token in tokens {
            if token.isEmpty {
                flushCurrent()
                continue
            }

            if let value = stripPrefix(token, prefix: worktreePrefix) {
                if currentPath != nil {
                    flushCurrent()
                }
                let pathString = decodeUTF8(value)
                currentPath = URL(fileURLWithPath: pathString).standardizedFileURL
            } else if let value = stripPrefix(token, prefix: headPrefix) {
                let commit = decodeUTF8(value)
                currentHead = commit.isEmpty ? nil : commit
            } else if let value = stripPrefix(token, prefix: branchRefPrefix) {
                let ref = decodeUTF8(value)
                if ref.hasPrefix(refsHeadsPrefix) {
                    currentBranch = String(ref.dropFirst(refsHeadsPrefix.count))
                } else if !ref.isEmpty {
                    currentBranch = ref
                }
            } else if matchesBytes(token, detachedBytes) {
                currentBranch = nil
            } else if matchesBytes(token, bareBytes) {
                isBare = true
            } else if matchesLocked(token) {
                isLocked = true
            }
        }

        flushCurrent()
        return worktrees
    }

    /// Decodes UTF-8 safely and truncates at a valid scalar boundary when `data.count > maxBytes`.
    static func decodePatchUTF8(data: Data, maxBytes: Int, forceTruncated: Bool = false) -> (text: String, isTruncated: Bool) {
        if !forceTruncated && data.count <= maxBytes {
            return (String(decoding: data, as: UTF8.self), false)
        }
        let targetLength = min(data.count, max(0, maxBytes))
        let safeEnd = utf8SafePrefixLength(data, maxLength: targetLength)
        let slice = data.prefix(safeEnd)
        return (String(decoding: slice, as: UTF8.self), true)
    }

    // MARK: - Byte helpers

    private static func splitOnNul(_ data: Data) -> [Data.SubSequence] {
        var result: [Data.SubSequence] = []
        var sliceStart = data.startIndex
        var cursor = data.startIndex

        while cursor < data.endIndex {
            if data[cursor] == nulByte {
                result.append(data[sliceStart..<cursor])
                sliceStart = data.index(after: cursor)
            }
            cursor = data.index(after: cursor)
        }

        if sliceStart < data.endIndex {
            result.append(data[sliceStart..<data.endIndex])
        }
        return result
    }

    private static func sliceAfterSpaces(_ slice: Data.SubSequence, count: Int) -> Data.SubSequence? {
        var seen = 0
        var cursor = slice.startIndex
        while cursor < slice.endIndex {
            if slice[cursor] == spaceByte {
                seen += 1
                if seen == count {
                    let next = slice.index(after: cursor)
                    return next <= slice.endIndex ? slice[next..<slice.endIndex] : nil
                }
            }
            cursor = slice.index(after: cursor)
        }
        return nil
    }

    private static func stripPrefix(_ slice: Data.SubSequence, prefix: [UInt8]) -> Data.SubSequence? {
        guard slice.count >= prefix.count else { return nil }
        var cursor = slice.startIndex
        for byte in prefix {
            if slice[cursor] != byte { return nil }
            cursor = slice.index(after: cursor)
        }
        return slice[cursor..<slice.endIndex]
    }

    private static func matchesBytes(_ slice: Data.SubSequence, _ expected: [UInt8]) -> Bool {
        guard slice.count == expected.count else { return false }
        var cursor = slice.startIndex
        for byte in expected {
            if slice[cursor] != byte { return false }
            cursor = slice.index(after: cursor)
        }
        return true
    }

    private static func matchesLocked(_ slice: Data.SubSequence) -> Bool {
        guard let rest = stripPrefix(slice, prefix: lockedPrefix) else { return false }
        return rest.isEmpty || rest.first == spaceByte
    }

    private static func isSingleByte(_ slice: Data.SubSequence, _ byte: UInt8) -> Bool {
        slice.count == 1 && slice[slice.startIndex] == byte
    }

    private static func parseASCIIInt(_ slice: Data.SubSequence) -> Int? {
        guard !slice.isEmpty else { return nil }
        var value = 0
        for byte in slice {
            guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else {
                return nil
            }
            let (shifted, mulOverflow) = value.multipliedReportingOverflow(by: 10)
            guard !mulOverflow else { return nil }
            let (sum, addOverflow) = shifted.addingReportingOverflow(Int(byte - UInt8(ascii: "0")))
            guard !addOverflow else { return nil }
            value = sum
        }
        return value
    }

    private static func statusFromCode(_ code: UInt8) -> GitFileChange.Status {
        switch code {
        case UInt8(ascii: "A"): .added
        case UInt8(ascii: "D"): .deleted
        case UInt8(ascii: "R"), UInt8(ascii: "C"): .renamed
        case UInt8(ascii: "U"): .conflicted
        case UInt8(ascii: "?"): .untracked
        default:                .modified
        }
    }

    private static func decodeUTF8(_ slice: Data.SubSequence) -> String {
        String(decoding: slice, as: UTF8.self)
    }

    private static func utf8SafePrefixLength(_ data: Data, maxLength: Int) -> Int {
        guard maxLength < data.count, maxLength > 0 else { return maxLength }

        // Walk back up to 3 bytes to inspect the last UTF-8 lead byte.
        var leadOffset = maxLength - 1
        let minOffset = max(0, maxLength - 4)
        while leadOffset > minOffset && (data[data.index(data.startIndex, offsetBy: leadOffset)] & 0xC0) == 0x80 {
            leadOffset -= 1
        }

        let leadByte = data[data.index(data.startIndex, offsetBy: leadOffset)]
        let expectedLength: Int
        if leadByte < 0x80 {
            expectedLength = 1
        } else if (leadByte & 0xE0) == 0xC0 {
            expectedLength = 2
        } else if (leadByte & 0xF0) == 0xE0 {
            expectedLength = 3
        } else if (leadByte & 0xF8) == 0xF0 {
            expectedLength = 4
        } else {
            // Stray continuation byte; safe to cut before it.
            return leadOffset
        }

        if leadOffset + expectedLength > maxLength {
            return leadOffset
        }
        return maxLength
    }
}
