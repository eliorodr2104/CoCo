import Foundation

/// Evaluates and manages explicitly saved, strictly scoped permission rules (`COCO-006`).
///
/// Rules never cross provider or project boundaries, missing/incomplete actions always prompt,
/// and deny rules win whenever both allow and deny rules match.
actor ACPPermissionPolicy {

    private var rules          : [ACPPermissionRule]
    private var allowsSafeReads: Bool
    private let storageURL     : URL?
    private let encoder        = JSONEncoder()
    private let decoder        = JSONDecoder()

    init(
        rules          : [ACPPermissionRule] = [],
        allowsSafeReads: Bool = false,
        storageURL     : URL? = nil
    ) {
        self.rules           = rules
        self.allowsSafeReads = allowsSafeReads
        self.storageURL      = storageURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func setAllowsSafeReads(_ allowed: Bool) {
        allowsSafeReads = allowed
    }

    func allowsSafeReadsDefault() -> Bool {
        allowsSafeReads
    }

    func load() {
        guard let storageURL,
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? decoder.decode([ACPPermissionRule].self, from: data) else {
            return
        }
        rules = decoded
    }

    func allRules() -> [ACPPermissionRule] {
        rules.sorted { $0.createdAt > $1.createdAt }
    }

    func recordRule(_ rule: ACPPermissionRule) {
        rules.removeAll {
            $0.provider == rule.provider
                && $0.projectPath == rule.projectPath
                && $0.toolKind == rule.toolKind
                && $0.matchTitle == rule.matchTitle
                && $0.decision == rule.decision
        }
        rules.append(rule)
        persist()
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
        guard let storageURL else { return }

        do {
            try CoCoAppSupport.ensureParentDirectory(for: storageURL)
            let data = try encoder.encode(rules)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Keep in-memory state consistent even if disk write fails.
        }
    }

    /// Returns the currently offered option ID matching a saved scoped rule or safe-read default,
    /// or `nil` if the user must be prompted. Deny always wins over allow.
    func evaluate(
        provider   : ModelProvider,
        projectPath: String?,
        request    : ACPPermissionRequest
    ) -> String? {
        guard let projectPath, !projectPath.isEmpty else {
            return nil
        }

        let rawTitle = request.toolCall?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let toolKind = request.toolCall?.kind

        if !rawTitle.isEmpty {
            let matches = rules.filter {
                $0.matches(
                    provider   : provider,
                    projectPath: projectPath,
                    toolKind   : toolKind,
                    title      : rawTitle
                )
            }
            if !matches.isEmpty {
                // Deny strictly wins conflicts.
                if matches.contains(where: { $0.decision == .deny }) {
                    return request.options.first {
                        $0.kind == .rejectOnce || $0.kind == .rejectAlways
                    }?.optionID
                }
                return request.options.first {
                    $0.kind == .allowOnce || $0.kind == .allowAlways
                }?.optionID
            }
        }

        // Only strictly read-only tool calls can bypass prompting when opted in; writes, deletes,
        // executes, moves, fetches, and untyped tool calls always prompt.
        if allowsSafeReads, toolKind == .read {
            return request.options.first { $0.kind == .allowOnce }?.optionID
                ?? request.options.first { $0.kind == .allowAlways }?.optionID
        }

        return nil
    }
}
