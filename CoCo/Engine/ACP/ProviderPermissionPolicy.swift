import Foundation

/// Evaluates and manages explicitly saved, strictly scoped permission rules (`COCO-006`).
///
/// Rules never cross provider or project boundaries, missing/incomplete actions always prompt,
/// and deny rules win whenever both allow and deny rules match.
actor ProviderPermissionPolicy {

    private var rules          : [ProviderPermissionRule]
    private var allowsSafeReads: Bool
    private var file           : PreservedJSONFile

    init(
        rules          : [ProviderPermissionRule] = [],
        allowsSafeReads: Bool = false,
        storageURL     : URL? = nil
    ) {
        self.rules           = rules
        self.allowsSafeReads = allowsSafeReads
        self.file            = PreservedJSONFile(url: storageURL)
    }

    func setAllowsSafeReads(_ allowed: Bool) {
        allowsSafeReads = allowed
    }

    func allowsSafeReadsDefault() -> Bool {
        allowsSafeReads
    }

    func load() {
        guard let saved = file.read([ProviderPermissionRule].self) else { return }

        rules = saved
    }

    func allRules() -> [ProviderPermissionRule] {
        rules.sorted { $0.createdAt > $1.createdAt }
    }

    func recordRule(_ rule: ProviderPermissionRule) {
        rules.removeAll {
            $0.provider == rule.provider
                && $0.projectPath == rule.projectPath
                && $0.toolKind == rule.toolKind
                && $0.matchTitle == rule.matchTitle
                && $0.targets == rule.targets
                && $0.decision == rule.decision
        }
        rules.append(rule)
        persist()
    }

    /// Saves the person's explicit decision about exactly what `request` asks. False when what it acts on cannot
    /// be told for certain, as then no rule could tell it from another.
    @discardableResult
    func remember(
        _ decision : ProviderPermissionRule.Decision,
        provider   : ModelProvider,
        projectPath: String,
        request    : ProviderPermissionRequest
    ) -> Bool {
        guard canRemember(request, projectPath: projectPath), let call = request.toolCall else { return false }

        recordRule(
            ProviderPermissionRule(
                provider   : provider,
                projectPath: projectPath,
                toolKind   : call.kind,
                matchTitle : Self.title(of: call),
                targets    : Self.targets(of: call, in: projectPath),
                decision   : decision
            )
        )
        return true
    }

    func canRemember(
        _ request  : ProviderPermissionRequest,
        projectPath: String?
    ) -> Bool {
        guard let projectPath, let call = request.toolCall else { return false }

        return !Self.title(of: call).isEmpty && !Self.targets(of: call, in: projectPath).isEmpty
    }

    func revokeRule(id: UUID) {
        rules.removeAll { $0.id == id }
        persist()
    }

    func revokeAll(forProjectPath projectPath: String) {
        rules.removeAll { $0.projectPath == projectPath }
        persist()
    }

    private func persist() {
        // Keep in-memory state consistent even if disk write fails.
        try? file.write(rules)
    }

    /// Returns the currently offered option ID matching a saved scoped rule or safe-read default,
    /// or `nil` if the user must be prompted. Deny always wins over allow.
    func evaluate(
        provider   : ModelProvider,
        projectPath: String?,
        request    : ProviderPermissionRequest
    ) -> String? {
        guard let projectPath, !projectPath.isEmpty, let call = request.toolCall else {
            return nil
        }

        let title = Self.title(of: call)

        if !title.isEmpty {
            let targets = Self.targets(of: call, in: projectPath)
            let matches = rules.filter {
                $0.matches(
                    provider   : provider,
                    projectPath: projectPath,
                    toolKind   : call.kind,
                    title      : title,
                    targets    : targets
                )
            }
            if !matches.isEmpty {
                // Deny strictly wins conflicts.
                let isDenied = matches.contains { $0.decision == .deny }
                return request.options.narrowest(for: isDenied ? .deny : .allow)?.optionID
            }
        }

        // Only strictly read-only tool calls can bypass prompting when opted in, and only for files that are
        // really in the project; writes, deletes, executes, moves, fetches, and untyped tool calls always
        // prompt, as does a "read" that runs a command or reaches an address.
        if allowsSafeReads, call.kind == .read, call.command == nil, call.address == nil,
           Self.areInside(call.locations, projectPath) {
            return request.options.narrowest(for: .allow)?.optionID
        }

        return nil
    }

    private static func title(of call: ProviderToolCallUpdate) -> String {
        call.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// Whether there are locations and each one, with its links and `..` followed, is in the project.
    private static func areInside(_ locations: [String], _ projectPath: String) -> Bool {
        guard !locations.isEmpty, let root = existingPath(projectPath) else { return false }

        return locations.allSatisfy { location in
            guard let path = existingPath(absolute(location, in: root)) else { return false }

            return path == root || path.hasPrefix(root + "/")
        }
    }

    /// What tells this call from another with the same title, in one order whatever the agent's: the command and
    /// its folder, and the files. Empty when that is not known for certain.
    private static func targets(of call: ProviderToolCallUpdate, in projectPath: String) -> [String] {
        guard let root = existingPath(projectPath) else { return [] }

        if call.command == nil {
            // Without its command or its arguments, any other tool could be doing anything.
            guard [.read, .edit, .delete, .move, .search].contains(call.kind), !call.locations.isEmpty else { return [] }
        }
        let paths = (call.locations + [call.directory].compactMap(\.self)).map { targetPath(absolute($0, in: root)) }
        guard !paths.contains(nil) else { return [] }

        let files = paths.prefix(call.locations.count).compactMap(\.self)
        let place = paths.dropFirst(call.locations.count).compactMap(\.self).map { "in \($0)" }
        return [call.command.map { "$ \($0)" }].compactMap(\.self) + place + Set(files).sorted()
    }

    private static func absolute(_ path: String, in root: String) -> String {
        path.isEmpty || path.hasPrefix("/") ? path : "\(root)/\(path)"
    }

    /// Where a path really leads, as the system follows it. Nil when nothing is there.
    private static func existingPath(_ path: String) -> String? {
        // C would read only what comes before a NUL.
        guard !path.isEmpty, !path.contains("\0"), let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }

        return String(cString: resolved)
    }

    /// As `existingPath`, and for a file yet to be written, where it would be in its folder.
    private static func targetPath(_ path: String) -> String? {
        if let existing = existingPath(path) { return existing }

        let name = (path as NSString).lastPathComponent
        // A link to nowhere has attributes of its own.
        guard ![".", ".."].contains(name), (try? FileManager.default.attributesOfItem(atPath: path)) == nil else { return nil }

        return existingPath((path as NSString).deletingLastPathComponent).map { "\($0)/\(name)" }
    }
}
