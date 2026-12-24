import Foundation

/// Opt-in local scanner discovering workspace folders, git `origin` remotes, and session counts
/// from Claude Code (`~/.claude/projects`), Codex (`~/.codex/sessions`), and standard developer
/// directories.
///
/// Strictly read-only and metadata-only: never reads credentials, tokens, `.env`, or cookies,
/// and never spawns subprocesses.
nonisolated enum LocalSessionImportService {

    private struct Entry {
        let url         : URL
        var sources     : Set<DiscoveredProject.Source> = []
        var sessionCount: Int = 0
        var titles      : [String] = []
    }

    static func discover(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        maxResults   : Int = 20
    ) -> [DiscoveredProject] {
        let fm = FileManager.default
        var entries: [String: Entry] = [:]

        func record(
            url         : URL,
            source      : DiscoveredProject.Source,
            sessionCount: Int = 0,
            title       : String? = nil
        ) {
            let standardized = url.standardizedFileURL
            let path = standardized.path
            // Skip ephemeral UUID-named worker directories (e.g. WorkerWorkspaces/<UUID>).
            guard UUID(uuidString: standardized.lastPathComponent) == nil else { return }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return }

            var entry = entries[path] ?? Entry(url: standardized)
            entry.sources.insert(source)
            entry.sessionCount += sessionCount
            if let title = sanitizedTitle(title),
               entry.titles.count < 3,
               !entry.titles.contains(title) {
                entry.titles.append(title)
            }
            entries[path] = entry
        }

        scanClaudeProjects(home: homeDirectory, fm: fm, record: record)
        scanCodexSessions(home: homeDirectory, fm: fm, record: record)
        scanDeveloperFolders(home: homeDirectory, fm: fm, record: record)

        let discovered = entries.values.map { entry in
            let primarySource: DiscoveredProject.Source
            if entry.sources.contains(.claudeCode) {
                primarySource = .claudeCode
            } else if entry.sources.contains(.codex) {
                primarySource = .codex
            } else {
                primarySource = .developerFolder
            }
            let name = entry.url.lastPathComponent.isEmpty ? entry.url.path : entry.url.lastPathComponent
            return DiscoveredProject(
                url                : entry.url,
                name               : name,
                gitRemote          : readSanitizedGitRemote(for: entry.url, fm: fm),
                source             : primarySource,
                recentSessionCount : entry.sessionCount,
                recentSessionTitles: entry.titles
            )
        }

        return discovered
            .sorted { lhs, rhs in
                if lhs.recentSessionCount != rhs.recentSessionCount {
                    return lhs.recentSessionCount > rhs.recentSessionCount
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            .prefix(maxResults)
            .map { $0 }
    }

    // MARK: - Claude Code (`~/.claude/projects`)

    private static func scanClaudeProjects(
        home  : URL,
        fm    : FileManager,
        record: (URL, DiscoveredProject.Source, Int, String?) -> Void
    ) {
        let projectsRoot = home.appendingPathComponent(".claude/projects")
        guard let projectDirs = try? fm.contentsOfDirectory(
            at                        : projectsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options                   : [.skipsHiddenFiles]
        ) else { return }

        for dir in projectDirs {
            let isDir = (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            guard let files = try? fm.contentsOfDirectory(
                at                        : dir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options                   : [.skipsHiddenFiles]
            ) else { continue }

            let jsonlFiles = files.filter { $0.pathExtension.lowercased() == "jsonl" }
            guard !jsonlFiles.isEmpty else { continue }

            let sorted = jsonlFiles.sorted { lhs, rhs in
                let ld = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rd = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return ld > rd
            }

            var cwdPath: String?
            var titles: [String] = []
            for file in sorted.prefix(10) {
                guard let head = readPrefix(of: file, maxBytes: 64 * 1024) else { continue }
                let lines = head.split(separator: "\n", maxSplits: 20, omittingEmptySubsequences: true)
                for line in lines {
                    guard let data = line.data(using: .utf8),
                          let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                    if cwdPath == nil, let cwd = obj["cwd"] as? String, !cwd.isEmpty {
                        cwdPath = cwd
                    }
                    if titles.count < 3,
                       (obj["type"] as? String) == "user",
                       let message = obj["message"] as? [String: Any] {
                        if let text = extractUserText(from: message) {
                            titles.append(text)
                        }
                    }
                }
            }
            if let cwdPath {
                record(URL(fileURLWithPath: cwdPath), .claudeCode, jsonlFiles.count, titles.first)
            }
        }
    }

    // MARK: - Codex (`~/.codex/sessions`)

    private static func scanCodexSessions(
        home  : URL,
        fm    : FileManager,
        record: (URL, DiscoveredProject.Source, Int, String?) -> Void
    ) {
        let sessionsRoot = home.appendingPathComponent(".codex/sessions")
        guard let enumerator = fm.enumerator(
            at                        : sessionsRoot,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options                   : [.skipsHiddenFiles]
        ) else { return }

        var candidates: [(url: URL, date: Date)] = []
        while let item = enumerator.nextObject() as? URL {
            guard item.pathExtension.lowercased() == "jsonl" else { continue }
            let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else { continue }
            candidates.append((item, values?.contentModificationDate ?? .distantPast))
        }

        // Cut only once they are in order: the disk gives them in its own.
        for candidate in candidates.sorted(by: { $0.date > $1.date }).prefix(60) {
            guard let head = readPrefix(of: candidate.url, maxBytes: 16 * 1024),
                  let firstLine = head.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true).first,
                  let data = firstLine.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }

            let payload = obj["payload"] as? [String: Any]
            let cwd = (payload?["cwd"] as? String) ?? (obj["cwd"] as? String)
            guard let cwd, !cwd.isEmpty else { continue }

            record(URL(fileURLWithPath: cwd), .codex, 1, nil)
        }
    }

    // MARK: - Standard developer directories

    private static func scanDeveloperFolders(
        home  : URL,
        fm    : FileManager,
        record: (URL, DiscoveredProject.Source, Int, String?) -> Void
    ) {
        let roots = [
            home.appendingPathComponent("Projects"),
            home.appendingPathComponent("Developer"),
            home.appendingPathComponent("Code"),
            home.appendingPathComponent("Workspace"),
            home.appendingPathComponent("Documents/GitHub"),
        ]
        let markers = [".git", "Package.swift", "package.json", "pyproject.toml", "Cargo.toml"]
        for root in roots {
            guard let children = try? fm.contentsOfDirectory(
                at                        : root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options                   : [.skipsHiddenFiles]
            ) else { continue }

            for folder in children {
                let isDir = (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDir else { continue }
                let looksLikeProject = markers.contains { marker in
                    fm.fileExists(atPath: folder.appendingPathComponent(marker).path)
                } || ((try? fm.contentsOfDirectory(atPath: folder.path))?.contains { $0.hasSuffix(".xcodeproj") } ?? false)
                if looksLikeProject {
                    record(folder, .developerFolder, 0, nil)
                }
            }
        }
    }

    // MARK: - Safe parsing helpers

    static func readSanitizedGitRemote(
        for folder: URL,
        fm        : FileManager = .default
    ) -> String? {
        let configURL = folder.appendingPathComponent(".git/config")
        guard let content = try? String(contentsOf: configURL, encoding: .utf8) else { return nil }

        var inOrigin = false
        for rawLine in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                inOrigin = line.lowercased() == "[remote \"origin\"]"
                continue
            }
            if inOrigin, line.lowercased().hasPrefix("url") {
                let parts = line.split(separator: "=", maxSplits: 1)
                guard parts.count == 2 else { continue }
                return sanitizeGitRemoteURL(String(parts[1]).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    static func sanitizeGitRemoteURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Handle SCP-like SSH syntax: git@github.com:org/repo.git
        if !trimmed.contains("://"), let atIndex = trimmed.firstIndex(of: "@"),
           let colonIndex = trimmed[atIndex...].firstIndex(of: ":") {
            let host = String(trimmed[trimmed.index(after: atIndex)..<colonIndex])
            var path = String(trimmed[trimmed.index(after: colonIndex)...])
            if path.hasSuffix(".git") { path.removeLast(4) }
            return path.isEmpty ? host : "\(host)/\(path)"
        }

        // Handle URL syntax while stripping any embedded user:password credentials.
        guard let url = URL(string: trimmed), let host = url.host else { return nil }
        var path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.hasSuffix(".git") { path.removeLast(4) }
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    private static func readPrefix(of url: URL, maxBytes: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private static func extractUserText(from message: [String: Any]) -> String? {
        if let content = message["content"] as? String {
            return sanitizedTitle(content)
        }
        if let blocks = message["content"] as? [[String: Any]] {
            for block in blocks where (block["type"] as? String) == "text" {
                if let text = block["text"] as? String, let cleaned = sanitizedTitle(text) {
                    return cleaned
                }
            }
        }
        return nil
    }

    private static func sanitizedTitle(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let singleLine = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !singleLine.isEmpty, !singleLine.hasPrefix("<") else { return nil }
        return singleLine.count > 60 ? String(singleLine.prefix(59)) + "…" : singleLine
    }
}
