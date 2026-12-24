import Foundation

/// Actor-owned atomic JSON persistence store for projects, threads, messages, events, drafts, and
/// provider-scoped session bindings (`COCO-011`).
///
/// The file is open to this account alone (`0600`). Unreadable or unsupported files are preserved verbatim beside `storageURL` before recovery.
actor DurableConversationStore {

    nonisolated let storageURL: URL?

    private var file          : PreservedJSONFile
    private var cachedSnapshot: PersistedConversationSnapshot = .empty

    init(storageURL: URL? = CoCoAppSupport.fileURL(named: "conversations.json")) {
        self.storageURL = storageURL
        self.file       = PreservedJSONFile(url: storageURL)
    }

    /// Returns `true` when a backing store file currently exists on disk.
    func hasPersistedFile() -> Bool {
        guard let storageURL else { return false }
        return FileManager.default.fileExists(atPath: storageURL.path)
    }

    /// Returns the backup location of the most recently recovered malformed file, if any.
    func lastMalformedBackupURL() -> URL? {
        file.backupURL
    }

    /// Why nothing can be saved for now: the file on disk is unreadable, and could not be moved aside.
    func blockedReason() -> String? {
        guard let storageURL, file.isBlocked else { return nil }

        return PreservedJSONFileError.unreadable(storageURL).localizedDescription
    }

    /// Whether an unreadable history is still beside this one, for the person to recover.
    func hasUnreadableCopy() -> Bool {
        file.hasUnreadableCopy
    }

    /// Loads the persisted snapshot from disk.
    ///
    /// If the file is malformed or uses an unsupported future schema version, the original bytes
    /// are preserved to a sibling `.corrupt-<timestamp>.json` backup file and this returns
    /// `(.empty, true)` so callers can recover without losing the unreadable data. When that backup
    /// cannot be made it returns `(.empty, false)`, and nothing is saved over the file: see `blockedReason()`.
    @discardableResult
    func load() -> (snapshot: PersistedConversationSnapshot, didRecoverFromMalformed: Bool) {
        guard storageURL != nil else {
            return (cachedSnapshot, false)
        }
        guard hasPersistedFile() else {
            file = PreservedJSONFile(url: storageURL)
            return (.empty, false)
        }

        cachedSnapshot = file.read(PersistedConversationSnapshot.self) {
            $0.schemaVersion <= PersistedConversationSnapshot.currentSchemaVersion
        } ?? .empty
        return (cachedSnapshot, file.backupURL != nil)
    }

    /// Atomically writes `snapshot` to disk and updates the in-memory cache only after commit.
    func save(_ snapshot: PersistedConversationSnapshot) throws(PreservedJSONFileError) {
        try file.write(snapshot)
        cachedSnapshot = snapshot
    }

    /// Removes a thread along with its messages, events, session bindings, and draft, then saves.
    func deleteThread(_ threadID: UUID) throws {
        var next = cachedSnapshot
        next.threads.removeAll { $0.id == threadID }
        next.messages.removeAll { $0.conversationID == threadID }
        next.events.removeAll { $0.conversationID == threadID }
        next.sessionBindings.removeAll { $0.conversationID == threadID }
        next.drafts.removeValue(forKey: threadID.uuidString)
        if next.selectedThreadID == threadID {
            next.selectedThreadID = nil
        }
        try save(next)
    }

    /// Removes a project and all threads belonging to it, along with their timeline records, then saves.
    func deleteProject(_ projectID: UUID) throws {
        var next = cachedSnapshot
        let removedThreadIDs = Set(
            next.threads
                .filter { $0.projectID == projectID }
                .map(\.id)
        )
        next.projects.removeAll { $0.id == projectID }
        next.threads.removeAll { $0.projectID == projectID }
        next.messages.removeAll { removedThreadIDs.contains($0.conversationID) }
        next.events.removeAll { removedThreadIDs.contains($0.conversationID) }
        next.sessionBindings.removeAll { removedThreadIDs.contains($0.conversationID) }
        for threadID in removedThreadIDs {
            next.drafts.removeValue(forKey: threadID.uuidString)
        }
        if let selected = next.selectedThreadID, removedThreadIDs.contains(selected) {
            next.selectedThreadID = nil
        }
        if next.draftProjectID == projectID {
            next.draftProjectID = next.projects.first?.id
        }
        try save(next)
    }

    /// Prunes old or excess threads per project and deletes their orphaned messages, events,
    /// session bindings, and drafts atomically.
    func prune(
        maxThreadsPerProject: Int? = nil,
        olderThan cutoff    : Date? = nil
    ) throws {
        var next = cachedSnapshot
        var keptIDs = Set(next.threads.map(\.id))

        if let cutoff {
            for thread in next.threads where thread.updatedAt < cutoff {
                keptIDs.remove(thread.id)
            }
        }

        if let maxThreadsPerProject, maxThreadsPerProject >= 0 {
            let grouped = Dictionary(
                grouping: next.threads.filter { keptIDs.contains($0.id) },
                by      : \.projectID
            )
            for group in grouped.values {
                let sorted = group.sorted { $0.updatedAt > $1.updatedAt }
                for dropped in sorted.dropFirst(maxThreadsPerProject) {
                    keptIDs.remove(dropped.id)
                }
            }
        }

        let removedIDs = Set(next.threads.map(\.id)).subtracting(keptIDs)
        guard !removedIDs.isEmpty else { return }

        next.threads.removeAll { removedIDs.contains($0.id) }
        next.messages.removeAll { removedIDs.contains($0.conversationID) }
        next.events.removeAll { removedIDs.contains($0.conversationID) }
        next.sessionBindings.removeAll { removedIDs.contains($0.conversationID) }
        for threadID in removedIDs {
            next.drafts.removeValue(forKey: threadID.uuidString)
        }
        if let selected = next.selectedThreadID, removedIDs.contains(selected) {
            next.selectedThreadID = nil
        }
        try save(next)
    }

    /// Removes the backing JSON file from disk and clears the cached snapshot.
    func deleteStoreFile() throws {
        cachedSnapshot = .empty
        file = PreservedJSONFile(url: storageURL)
        guard let storageURL,
              FileManager.default.fileExists(atPath: storageURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: storageURL)
    }
}
