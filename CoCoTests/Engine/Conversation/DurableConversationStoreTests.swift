import Foundation
import Testing
@testable import CoCo

struct DurableConversationStoreTests {

    private func makeTempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-durable-store-tests-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("Round-trips projects, threads, ordered messages, events, and provider-scoped session bindings")
    func roundTripsCompleteSnapshot() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store = DurableConversationStore(storageURL: fileURL)

        let projectID = UUID()
        let threadA   = UUID()
        let threadB   = UUID()
        let authorID  = UUID()
        let quotedID  = UUID()
        let baseDate  = Date(timeIntervalSince1970: 1_750_000_000.25)

        let attachment = MessageAttachment(
            name     : "spec.md",
            kind     : .text,
            byteCount: 2048,
            file     : "spec-ref.txt"
        )
        let quote = MessageQuote(
            messageID: quotedID,
            authorID : authorID,
            text     : "Original quoted line"
        )
        let suggestion = TerminalCommandSuggestion(
            id     : "login",
            label  : "Login",
            command: "codex login",
            note   : "Re-authenticate"
        )

        let message1 = MessageSnapshot(
            id            : quotedID,
            conversationID: threadA,
            authorID      : nil,
            text          : "First user message",
            createdAt     : baseDate,
            sequence      : 1,
            delivery      : .completed,
            quotes        : [],
            attachments   : [attachment],
            isSteered     : false
        )
        let message2 = MessageSnapshot(
            id            : UUID(),
            conversationID: threadA,
            authorID      : authorID,
            text          : "Steered reply",
            createdAt     : baseDate.addingTimeInterval(0.5),
            sequence      : 2,
            delivery      : .interrupted,
            quotes        : [quote],
            attachments   : [],
            isSteered     : true
        )

        let event1 = ConversationEvent(
            id            : UUID(),
            conversationID: threadA,
            authorID      : authorID,
            timestamp     : baseDate.addingTimeInterval(1.0),
            localOrder    : 1,
            type          : .toolStarted,
            summary       : "Running build",
            detail        : "xcodebuild test"
        )
        let event2 = ConversationEvent(
            id            : UUID(),
            conversationID: threadA,
            authorID      : authorID,
            timestamp     : baseDate.addingTimeInterval(1.0),
            localOrder    : 2,
            type          : .executionFailed,
            summary       : "Failed",
            detail        : "Auth required",
            suggestions   : [suggestion]
        )

        let binding = PersistedConversationSnapshot.SessionBinding(
            conversationID: threadA,
            provider      : .codex,
            sessionID     : "sess-123",
            profilePath   : "/opt/homebrew/bin/codex",
            cwd           : "/tmp/sample-project"
        )

        let snapshot = PersistedConversationSnapshot(
            projects: [
                .init(
                    id        : projectID,
                    name      : "Sample",
                    folderPath: "/tmp/sample-project",
                    isExpanded: true
                ),
            ],
            threads: [
                .init(id: threadA, projectID: projectID, title: "Thread A", status: .waiting, updatedAt: baseDate),
                .init(id: threadB, projectID: projectID, title: "Thread B", status: .idle, updatedAt: baseDate.addingTimeInterval(10)),
            ],
            messages        : [message1, message2].map(PersistedConversationSnapshot.MessageRecord.init(from:)),
            events          : [event2, event1].map(PersistedConversationSnapshot.EventRecord.init(from:)),
            sessionBindings : [binding],
            selectedThreadID: threadA,
            draftProjectID  : projectID,
            drafts          : [
                threadB: ThreadDraft(
                    text          : "Queued note",
                    quotes        : [quote],
                    attachments   : [attachment],
                    modelSelection: ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .high)
                ),
            ]
        )

        try await store.save(snapshot)
        #expect(await store.hasPersistedFile() == true)

        let reloaded = DurableConversationStore(storageURL: fileURL)
        let loaded = await reloaded.load()
        #expect(loaded.didRecoverFromMalformed == false)
        #expect(loaded.snapshot.schemaVersion == PersistedConversationSnapshot.currentSchemaVersion)
        #expect(loaded.snapshot.projects == snapshot.projects)
        #expect(loaded.snapshot.threads == snapshot.threads)
        #expect(loaded.snapshot.messages == snapshot.messages)
        #expect(loaded.snapshot.events == snapshot.events)
        #expect(loaded.snapshot.sessionBindings == [binding])
        #expect(loaded.snapshot.selectedThreadID == threadA)
        #expect(loaded.snapshot.draftProjectID == projectID)
        #expect(loaded.snapshot.typedDrafts == snapshot.typedDrafts)

        let orderedEvents = loaded.snapshot.eventsByConversation[threadA] ?? []
        #expect(orderedEvents.map(\.id) == [event1.id, event2.id])
        #expect(orderedEvents.last?.suggestions == [suggestion])

        let restoredMessages = loaded.snapshot.messagesByConversation[threadA] ?? []
        #expect(restoredMessages.map(\.id) == [message1.id, message2.id])
        #expect(restoredMessages[0].attachments == [attachment])
        #expect(restoredMessages[1].quotes == [quote])
        #expect(restoredMessages[1].isSteered == true)
        #expect(restoredMessages[1].delivery == .interrupted)
    }

    @Test("Never writes credentials, tokens, raw transport frames, or attachment bytes")
    func excludesSecretsAndRawPayloads() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store = DurableConversationStore(storageURL: fileURL)
        let projectID = UUID()
        let threadID  = UUID()

        let snapshot = PersistedConversationSnapshot(
            projects: [.init(id: projectID, name: "Clean", folderPath: "/tmp/clean")],
            threads : [.init(id: threadID, projectID: projectID, title: "Hello", status: .idle, updatedAt: Date())],
            messages: [
                .init(
                    id            : UUID(),
                    conversationID: threadID,
                    text          : "Hi",
                    createdAt     : Date(),
                    sequence      : 1,
                    attachments   : [
                        MessageAttachment(name: "photo.png", kind: .png, byteCount: 4096, file: "ref.png"),
                    ]
                ),
            ],
            sessionBindings: [
                .init(
                    conversationID: threadID,
                    provider      : .claudeCode,
                    sessionID     : "s-1",
                    profilePath   : "/usr/local/bin/claude",
                    cwd           : "/tmp/clean"
                ),
            ]
        )
        try await store.save(snapshot)

        let rawJSON = try String(contentsOf: fileURL, encoding: .utf8)
        let forbiddenKeys = [
            "apiKey", "api_key", "accessToken", "access_token", "refreshToken",
            "authorization", "password", "secret", "rawFrame", "environment",
            "attachmentBytes", "base64",
        ]
        for key in forbiddenKeys {
            #expect(!rawJSON.contains("\"\(key)\""), "Persisted JSON must not contain key \(key)")
        }
    }

    @Test("Recovers from malformed JSON while preserving the original corrupt file as a backup")
    func recoversMalformedFileWithBackup() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let originalCorruptBytes = Data("{not valid json :::".utf8)
        try originalCorruptBytes.write(to: fileURL)

        let store = DurableConversationStore(storageURL: fileURL)
        let loaded = await store.load()

        #expect(loaded.didRecoverFromMalformed == true)
        #expect(loaded.snapshot == .empty)

        let backupURL = try #require(await store.lastMalformedBackupURL())
        #expect(FileManager.default.fileExists(atPath: backupURL.path))
        #expect(try Data(contentsOf: backupURL) == originalCorruptBytes)
    }

    @Test("A backup that cannot be made is not told as one, and nothing is saved over the unreadable file")
    func failedBackupIsReported() async throws {
        let tempDir = makeTempDirectory()
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }
        let fileURL  = tempDir.appendingPathComponent("conversations.json")
        let original = Data("{not valid json :::".utf8)
        try original.write(to: fileURL)
        // Nothing can be moved out of a folder that cannot be written.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: tempDir.path)

        let store  = DurableConversationStore(storageURL: fileURL)
        let loaded = await store.load()
        #expect(loaded.didRecoverFromMalformed == false)
        #expect(loaded.snapshot == .empty)
        #expect(await store.lastMalformedBackupURL() == nil)
        #expect(await store.blockedReason()?.contains("conversations.json") == true)
        #expect(await store.hasUnreadableCopy())
        await #expect(throws: PreservedJSONFileError.self) { try await store.save(.empty) }
        #expect(try Data(contentsOf: fileURL) == original)

        // As soon as it can be moved, it is, and saving goes on.
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
        try await store.save(.empty)
        let backupURL = try #require(await store.lastMalformedBackupURL())
        #expect(try Data(contentsOf: backupURL) == original)
        #expect(await store.load().snapshot == .empty)
        #expect(await store.blockedReason() == nil)
    }

    @Test("Treats unsupported future schema version as malformed recovery without losing bytes")
    func preservesFutureSchemaFile() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let futureBytes = Data(#"{"schemaVersion":999,"projects":[],"threads":[]}"#.utf8)
        try futureBytes.write(to: fileURL)

        let store = DurableConversationStore(storageURL: fileURL)
        let loaded = await store.load()

        #expect(loaded.didRecoverFromMalformed == true)
        let backupURL = try #require(await store.lastMalformedBackupURL())
        #expect(try Data(contentsOf: backupURL) == futureBytes)
    }

    @Test("An event of a kind this version does not know is left out, and the rest of the file is read; a handoff comes back whole")
    func skipsUnknownEventKinds() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let threadID = UUID()
        let handoff  = ProviderHandoff(from: .codex, to: .claudeCode, model: "Opus 5.5")
        let events   = [
            ConversationEvent(conversationID: threadID, localOrder: 1, type: .providerChanged, handoff: handoff),
            ConversationEvent(conversationID: threadID, localOrder: 2, type: .contextFreshStart),
        ]
        try await DurableConversationStore(storageURL: fileURL).save(
            PersistedConversationSnapshot(projects: [], threads: [], events: events.map(PersistedConversationSnapshot.EventRecord.init(from:)))
        )
        let written = try String(contentsOf: fileURL, encoding: .utf8)
        try Data(written.replacing("contextFreshStart", with: "somethingNew").utf8).write(to: fileURL)

        let loaded = await DurableConversationStore(storageURL: fileURL).load()
        #expect(loaded.snapshot.events.map(\.event.handoff) == [handoff])
    }

    @Test("Deletes threads/projects and prunes old entries with their orphaned records")
    func deletesAndPrunesAtomically() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store = DurableConversationStore(storageURL: fileURL)

        let projectA = UUID()
        let projectB = UUID()
        let t1 = UUID()
        let t2 = UUID()
        let t3 = UUID()
        let tB = UUID()
        let now = Date()

        let snapshot = PersistedConversationSnapshot(
            projects: [
                .init(id: projectA, name: "A"),
                .init(id: projectB, name: "B"),
            ],
            threads: [
                .init(id: t1, projectID: projectA, title: "Oldest", updatedAt: now.addingTimeInterval(-300)),
                .init(id: t2, projectID: projectA, title: "Middle", updatedAt: now.addingTimeInterval(-100)),
                .init(id: t3, projectID: projectA, title: "Newest", updatedAt: now),
                .init(id: tB, projectID: projectB, title: "Other", updatedAt: now),
            ],
            messages: [
                .init(id: UUID(), conversationID: t1, text: "m1", createdAt: now, sequence: 1),
                .init(id: UUID(), conversationID: t2, text: "m2", createdAt: now, sequence: 1),
                .init(id: UUID(), conversationID: t3, text: "m3", createdAt: now, sequence: 1),
                .init(id: UUID(), conversationID: tB, text: "mB", createdAt: now, sequence: 1),
            ],
            sessionBindings: [
                .init(conversationID: t1, provider: .codex, sessionID: "s1"),
                .init(conversationID: t3, provider: .codex, sessionID: "s3"),
                .init(conversationID: tB, provider: .claudeCode, sessionID: "sB"),
            ],
            selectedThreadID: t1,
            draftProjectID  : projectB,
            drafts          : [
                t1: ThreadDraft(text: "stale draft"),
                t3: ThreadDraft(text: "fresh draft"),
            ]
        )

        try await store.save(snapshot)
        try await store.prune(maxThreadsPerProject: 2)

        var current = await store.load().snapshot
        #expect(Set(current.threads.map(\.id)) == [t2, t3, tB])
        #expect(!current.messages.contains { $0.conversationID == t1 })
        #expect(!current.sessionBindings.contains { $0.conversationID == t1 })
        #expect(current.typedDrafts[t1] == nil)
        #expect(current.selectedThreadID == nil)

        try await store.deleteThread(t2)
        current = await store.load().snapshot
        #expect(Set(current.threads.map(\.id)) == [t3, tB])

        try await store.deleteProject(projectB)
        current = await store.load().snapshot
        #expect(current.projects.map(\.id) == [projectA])
        #expect(current.threads.map(\.id) == [t3])
        #expect(current.draftProjectID == projectA)

        try await store.deleteStoreFile()
        #expect(await store.hasPersistedFile() == false)
    }

    @Test("Marks in-flight threads and messages as interrupted on relaunch")
    func marksInterruptedWorkExplicitly() {
        let projectID = UUID()
        let workingID = UUID()
        let idleID    = UUID()

        var snapshot = PersistedConversationSnapshot(
            projects: [.init(id: projectID, name: "P")],
            threads : [
                .init(id: workingID, projectID: projectID, title: "Running", status: .working, updatedAt: Date()),
                .init(id: idleID, projectID: projectID, title: "Done", status: .finished, updatedAt: Date()),
            ],
            messages: [
                .init(id: UUID(), conversationID: workingID, text: "Partial", createdAt: Date(), sequence: 1, delivery: .responding),
                .init(id: UUID(), conversationID: workingID, text: "Queued", createdAt: Date(), sequence: 2, delivery: .pending),
                .init(id: UUID(), conversationID: idleID, text: "Complete", createdAt: Date(), sequence: 1, delivery: .completed),
            ]
        )

        snapshot.markInterruptedWork()

        #expect(snapshot.threads.first { $0.id == workingID }?.status == .error)
        #expect(snapshot.threads.first { $0.id == idleID }?.status == .finished)
        #expect(snapshot.messages[0].delivery == .interrupted)
        #expect(snapshot.messages[1].delivery == .interrupted)
        #expect(snapshot.messages[2].delivery == .completed)
    }

    @Test("A chat that waited for an answer does not wait after a relaunch, and its open turn is over")
    func endsWaitingAndOpenTurns() throws {
        let project = UUID()
        let waiting = UUID()
        let done    = UUID()
        let now     = Date(timeIntervalSince1970: 1_750_000_000)
        func event(_ chat: UUID, _ type: ConversationEventType, _ order: Int) -> PersistedConversationSnapshot.EventRecord {
            .init(id: UUID(), conversationID: chat, timestamp: now + Double(order), localOrder: order, type: type)
        }
        var snapshot = PersistedConversationSnapshot(
            projects: [.init(id: project, name: "P")],
            threads : [
                .init(id: waiting, projectID: project, title: "Asks", status: .waiting, updatedAt: now),
                .init(id: done, projectID: project, title: "Done", status: .finished, updatedAt: now),
            ],
            messages: [
                .init(id: UUID(), conversationID: waiting, authorID: UUID(), text: "Half", createdAt: now + 9, sequence: 1, delivery: .responding),
            ],
            events  : [
                event(waiting, .executionStarted, 1), event(waiting, .interaction, 2),
                event(done, .executionStarted, 1), event(done, .executionCompleted, 2),
            ]
        )
        snapshot.markInterruptedWork()

        #expect(snapshot.threads.map(\.status) == [.error, .finished])
        #expect(snapshot.messages.map(\.delivery) == [.interrupted])
        #expect(snapshot.events.filter { $0.conversationID == done }.count == 2)
        let last = try #require(snapshot.eventsByConversation[waiting]?.last)
        #expect(last.type == .executionStopped)
        #expect(last.timestamp > now + 9)

        let once = snapshot
        snapshot.markInterruptedWork()
        #expect(snapshot == once)
    }

    @Test("Decodes legacy schema-1 snapshot without queue, waitingSteered, or new SessionBinding fields")
    func decodesLegacySchema1Snapshot() throws {
        let projectID = UUID()
        let threadID  = UUID()
        let json = """
        {
          "schemaVersion": 1,
          "projects": [
            { "id": "\(projectID.uuidString)", "name": "Legacy", "isExpanded": true }
          ],
          "threads": [
            { "id": "\(threadID.uuidString)", "projectID": "\(projectID.uuidString)", "title": "Old", "status": "idle", "updatedAt": 0 }
          ],
          "messages": [],
          "events": [],
          "sessionBindings": [
            {
              "conversationID": "\(threadID.uuidString)",
              "provider": "codex",
              "sessionID": "legacy-sess-1",
              "profilePath": "/usr/local/bin/codex",
              "cwd": "/tmp/legacy"
            }
          ],
          "drafts": {
            "\(threadID.uuidString)": {
              "text": "Legacy draft",
              "attachments": []
            }
          }
        }
        """

        let decoded = try JSONDecoder().decode(PersistedConversationSnapshot.self, from: Data(json.utf8))
        #expect(decoded.schemaVersion == 1)

        let draft = try #require(decoded.typedDrafts[threadID])
        #expect(draft.text == "Legacy draft")
        #expect(draft.queue == nil)
        #expect(draft.waitingSteered == nil)
        #expect(draft.hasContent == true)
        #expect(draft.isEmpty == false)

        let binding = try #require(decoded.sessionBindings.first)
        #expect(binding.sessionID == "legacy-sess-1")
        #expect(binding.profileID == nil)
        #expect(binding.accountID == nil)
        #expect(binding.lastKnownMessageID == nil)
        #expect(binding.modelSelection == nil)
    }

    @Test("A file from before unread, pinned and archived chats is read, not taken for a corrupt one")
    func readsThreadsWithoutTheNewFields() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store   = DurableConversationStore(storageURL: fileURL)
        let project = UUID()
        let used    = UUID()
        let asking  = UUID()
        let made    = Date(timeIntervalSince1970: 1_750_000_000)
        try await store.save(PersistedConversationSnapshot(
            projects: [.init(id: project, name: "P")],
            threads : [
                .init(id: used, projectID: project, title: "Used", status: .finished, updatedAt: made),
                .init(id: asking, projectID: project, title: "Asks", status: .waiting, updatedAt: made),
            ],
            messages: [
                .init(id: UUID(), conversationID: used, text: "Later", createdAt: made + 3_600, sequence: 1),
            ]
        ))

        // Nothing to say of a chat is nothing written, which is the file as the version before made it.
        let object  = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: fileURL)) as? [String: Any])
        let records = try #require(object["threads"] as? [[String: Any]])
        #expect(records.allSatisfy { Set($0.keys) == ["id", "projectID", "title", "status", "updatedAt"] })

        let loaded = await store.load()
        #expect(!loaded.didRecoverFromMalformed)
        #expect(await store.hasUnreadableCopy() == false)
        var snapshot = loaded.snapshot
        snapshot.markInterruptedWork()

        let threads = snapshot.restoreSidebarProjects().projects.flatMap(\.threads)
        #expect(threads.map(\.id) == [used, asking])
        #expect(threads.map(\.status) == [.finished, .error])
        #expect(threads.allSatisfy { !$0.hasUnreadReply && !$0.isPinned && !$0.isArchived && $0.archivedAt == nil })
        // It was used after it was made, which only its messages say.
        #expect(threads[0].lastMessageAt == made + 3_600)
        #expect(threads[1].lastMessageAt == made)
    }

    @Test("Who answered in a chat of an earlier file is told by its sessions, and of several by its composer")
    func findsProvidersOfEarlierFiles() {
        let project = UUID()
        let ids     = (0 ..< 4).map { _ in UUID() }
        func binding(_ id: UUID, _ provider: ModelProvider) -> PersistedConversationSnapshot.SessionBinding {
            .init(conversationID: id, provider: provider, sessionID: "s")
        }
        let snapshot = PersistedConversationSnapshot(
            projects       : [.init(id: project, name: "P")],
            threads        : ids.enumerated().map { index, id in
                .init(id: id, projectID: project, title: "\(index)", updatedAt: Date(timeIntervalSince1970: -Double(index)), provider: index == 3 ? .kimi : nil)
            },
            sessionBindings: [binding(ids[0], .claudeCode), binding(ids[0], .codex), binding(ids[1], .codex), binding(ids[3], .codex)],
            drafts         : [
                ids[0]: ThreadDraft(modelSelection: ModelSelection(provider: .claudeCode, model: "m")),
                // Chosen, and never asked.
                ids[2]: ThreadDraft(modelSelection: ModelSelection(provider: .gemini, model: "m")),
            ]
        )
        #expect(snapshot.restoreSidebarProjects().projects[0].threads.map(\.provider) == [.claudeCode, .codex, nil, .kimi])
    }

    @Test("Unread, pinned and archived chats are saved and found again")
    func roundTripsThreadState() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store    = DurableConversationStore(storageURL: tempDir.appendingPathComponent("conversations.json"))
        let made     = Date(timeIntervalSince1970: 1_750_000_000)
        let projects = [SidebarProject(name: "P", threads: [
            SidebarThread(title: "New", lastMessageAt: made + 2, status: .finished, hasUnreadReply: true, isPinned: true, provider: .mistral),
            SidebarThread(title: "Old", lastMessageAt: made + 1, isArchived: true, archivedAt: made + 9),
            SidebarThread(title: "Plain", lastMessageAt: made),
        ])]
        let records = PersistedConversationSnapshot.fromSidebarProjects(projects, expandedProjectIDs: [])
        try await store.save(PersistedConversationSnapshot(projects: records.projects, threads: records.threads))

        var snapshot = await store.load().snapshot
        snapshot.markInterruptedWork()
        #expect(snapshot.restoreSidebarProjects().projects == projects)
    }

    @Test("A file from before pinned and archived projects is read, and one with none of them is written as it was")
    func readsProjectsWithoutTheNewFields() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store   = DurableConversationStore(storageURL: fileURL)
        let project = UUID()
        let chat    = UUID()
        try Data("""
        {"schemaVersion": 1, "projects": [{"id": "\(project)", "name": "Old", "folderPath": "/tmp/old", "isExpanded": true}],
         "threads": [{"id": "\(chat)", "projectID": "\(project)", "title": "Chat", "status": "idle", "updatedAt": 0}],
         "messages": [], "events": [], "sessionBindings": [], "drafts": {}}
        """.utf8).write(to: fileURL)

        let loaded = await store.load()
        #expect(!loaded.didRecoverFromMalformed)
        let restored = loaded.snapshot.restoreSidebarProjects()
        #expect(restored.projects.map(\.name) == ["Old"] && restored.expandedProjectIDs == [project])
        #expect(restored.projects.allSatisfy { !$0.isPinned && !$0.isArchived && $0.archivedAt == nil })
        #expect(restored.projects.flatMap(\.threads).map(\.id) == [chat])

        let parts = PersistedConversationSnapshot.fromSidebarProjects(restored.projects, expandedProjectIDs: [])
        try await store.save(PersistedConversationSnapshot(projects: parts.projects, threads: parts.threads))
        let object  = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: fileURL)) as? [String: Any])
        let records = try #require(object["projects"] as? [[String: Any]])
        #expect(records.map { Set($0.keys) } == [["id", "name", "folderPath", "isExpanded"]])
    }

    @Test("Renamed, pinned and archived projects are saved and found again, with their chats, for this account alone")
    func roundTripsProjectState() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("conversations.json")
        let store   = DurableConversationStore(storageURL: fileURL)
        let made    = Date(timeIntervalSince1970: 1_750_000_000)
        let sidebar = SidebarViewModel(projects: ["One", "Two", "Three"].map {
            SidebarProject(name: $0, folderURL: URL(filePath: "/tmp/\($0)"), threads: [SidebarThread(title: "Chat of \($0)", lastMessageAt: made)])
        })
        let ids = sidebar.projects.map(\.id)
        sidebar.renameProject(ids[0], to: "First")
        sidebar.setPinned(true, forProject: ids[1])
        sidebar.setArchived(true, forProject: ids[2], now: made + 9)

        let parts = sidebar.exportSnapshotParts()
        try await store.save(PersistedConversationSnapshot(projects: parts.projects, threads: parts.threads))
        let mode = try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)

        let restored = await store.load().snapshot.restoreSidebarProjects().projects
        #expect(restored == sidebar.projects)
        #expect(restored.map(\.name) == ["First", "Two", "Three"])
        #expect(restored.map(\.isPinned) == [false, true, false] && restored.map(\.archivedAt) == [nil, nil, made + 9])
    }

    @Test("Round-trips queued and waitingSteered arrays, stores empty arrays as nil, and preserves hasContent vs isEmpty")
    func roundTripsQueuedAndSteeredDrafts() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL  = tempDir.appendingPathComponent("conversations.json")
        let store    = DurableConversationStore(storageURL: fileURL)
        let threadA  = UUID()
        let threadB  = UUID()
        let model    = ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .high)
        let queued   = QueuedDraft(text: "Queued follow-up", modelSelection: model)
        let steered  = QueuedDraft(text: "Steer now", modelSelection: model)
        let msgID    = UUID()
        let profID   = UUID()

        let emptyDraft = ThreadDraft(queue: [], waitingSteered: [])
        #expect(emptyDraft.queue == nil)
        #expect(emptyDraft.waitingSteered == nil)
        #expect(emptyDraft.hasContent == false)
        #expect(emptyDraft.isEmpty == true)

        let queueOnlyDraft = ThreadDraft(text: "   ", queue: [queued], waitingSteered: [steered])
        #expect(queueOnlyDraft.hasContent == false)
        #expect(queueOnlyDraft.isEmpty == false)

        let binding = PersistedConversationSnapshot.SessionBinding(
            conversationID    : threadA,
            provider          : .claudeCode,
            sessionID         : "remote-claude-9",
            profilePath       : "/opt/homebrew/bin/claude",
            cwd               : "/tmp/repo",
            profileID         : profID,
            accountID         : "acct-42",
            lastKnownMessageID: msgID,
            modelSelection    : model
        )

        let snapshot = PersistedConversationSnapshot(
            sessionBindings: [binding],
            drafts: [
                threadA: queueOnlyDraft,
                threadB: emptyDraft,
            ]
        )

        try await store.save(snapshot)
        let rawJSON = try String(contentsOf: fileURL, encoding: .utf8)
        let decoded = await store.load().snapshot

        let restoredA = try #require(decoded.typedDrafts[threadA])
        #expect(restoredA.queue == [queued])
        #expect(restoredA.waitingSteered == [steered])

        let restoredB = try #require(decoded.typedDrafts[threadB])
        #expect(restoredB.queue == nil)
        #expect(restoredB.waitingSteered == nil)
        #expect(decoded.sessionBindings == [binding])

        // Verify empty arrays were omitted from JSON rather than encoded as `[]`.
        let jsonData = Data(rawJSON.utf8)
        let object = try #require(try JSONSerialization.jsonObject(with: jsonData) as? [String: Any])
        let draftsDict = try #require(object["drafts"] as? [String: [String: Any]])
        let threadBDict = try #require(draftsDict[threadB.uuidString])
        #expect(threadBDict["queue"] == nil)
        #expect(threadBDict["waitingSteered"] == nil)
    }

    @Test("Delete and prune clean up drafts carrying queued/steered items and extended session bindings")
    func deleteAndPruneCleanUpQueuedDraftsAndBindings() async throws {
        let tempDir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL   = tempDir.appendingPathComponent("conversations.json")
        let store     = DurableConversationStore(storageURL: fileURL)
        let projectID = UUID()
        let tDrop     = UUID()
        let tKeep     = UUID()
        let now       = Date()

        let snapshot = PersistedConversationSnapshot(
            projects: [.init(id: projectID, name: "P")],
            threads: [
                .init(id: tDrop, projectID: projectID, title: "Drop", updatedAt: now.addingTimeInterval(-60)),
                .init(id: tKeep, projectID: projectID, title: "Keep", updatedAt: now),
            ],
            sessionBindings: [
                .init(conversationID: tDrop, provider: .codex, sessionID: "s-drop", profileID: UUID(), accountID: "a1"),
                .init(conversationID: tKeep, provider: .codex, sessionID: "s-keep", profileID: UUID(), accountID: "a2"),
            ],
            drafts: [
                tDrop: ThreadDraft(queue: [QueuedDraft(text: "stale q")], waitingSteered: [QueuedDraft(text: "stale s")]),
                tKeep: ThreadDraft(queue: [QueuedDraft(text: "fresh q")]),
            ]
        )

        try await store.save(snapshot)
        try await store.deleteThread(tDrop)

        let after = await store.load().snapshot
        #expect(after.typedDrafts[tDrop] == nil)
        #expect(after.typedDrafts[tKeep]?.queue?.map(\.text) == ["fresh q"])
        #expect(after.sessionBindings.map(\.conversationID) == [tKeep])
    }
}
