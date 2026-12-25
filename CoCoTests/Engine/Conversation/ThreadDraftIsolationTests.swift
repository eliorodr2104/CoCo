#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ThreadDraftIsolationTests {

    private final class NoopWorkspaceOpening: WorkspaceOpening {
        @discardableResult
        func open(_ url: URL) -> Bool { true }
        func icon(forFile path: String) -> NSImage { NSImage() }
        var reducesMotion: Bool { true }
    }

    private func makeViewModel(initialConversationID: UUID) -> ConversationViewModel {
        let bridge   = ProviderPermissionBridge()
        let registry = ProviderRegistry(
            permissionHandler: bridge,
            profileStore     : ProviderProfileStore(fileURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil)
        )
        return ConversationViewModel(
            conversationID  : initialConversationID,
            assistantName   : "CoCo",
            source          : InMemoryConversationSource(),
            workspace       : NoopWorkspaceOpening(),
            acpRegistry     : registry,
            permissionBridge: bridge
        )
    }

    @Test("Switching threads isolates text, quote, attachments, and modelSelection without leakage")
    func switchingThreadsIsolatesDrafts() {
        let threadA = UUID()
        let threadB = UUID()
        let threadC = UUID()
        let vm = makeViewModel(initialConversationID: threadA)

        let quoteA = MessageQuote(messageID: UUID(), authorID: UUID(), text: "Quote for A")
        let attA = MessageAttachment(name: "a.swift", kind: .text, byteCount: 128, file: "a-ref.txt")
        let modelA = ModelSelection(provider: .claudeCode, model: "claude-opus-4-6", effort: .high)

        vm.composer.draft = "Draft for thread A"
        vm.composer.draftQuotes = [quoteA]
        vm.composer.addAttachments([attA])
        vm.composer.selectModel(modelA)

        vm.openConversation(threadB)
        #expect(vm.composer.draft.isEmpty)
        #expect(vm.composer.draftQuotes.isEmpty)
        #expect(vm.composer.attachments.isEmpty)
        #expect(vm.composer.modelSelection == vm.composer.defaultModelSelection)

        let quoteB = MessageQuote(messageID: UUID(), authorID: nil, text: "Quote for B")
        let modelB = ModelSelection(provider: .gemini, model: "gemini-2.5-pro", effort: .low)
        vm.composer.draft = "Draft for thread B"
        vm.composer.draftQuotes = [quoteB]
        vm.composer.selectModel(modelB)

        vm.openConversation(threadA)
        #expect(vm.composer.draft == "Draft for thread A")
        #expect(vm.composer.draftQuotes == [quoteA])
        #expect(vm.composer.attachments == [attA])
        #expect(vm.composer.modelSelection == modelA)

        vm.openConversation(threadC)
        #expect(vm.composer.draft.isEmpty)
        #expect(vm.composer.draftQuotes.isEmpty)
        #expect(vm.composer.attachments.isEmpty)
        #expect(vm.composer.modelSelection == vm.composer.defaultModelSelection)

        vm.openConversation(threadB)
        #expect(vm.composer.draft == "Draft for thread B")
        #expect(vm.composer.draftQuotes == [quoteB])
        #expect(vm.composer.attachments.isEmpty)
        #expect(vm.composer.modelSelection == modelB)
    }

    @Test("Restoring initial conversation loads its saved draft without overwriting")
    func restoreInitialConversationPreservesDraft() {
        let threadA = UUID()
        let threadB = UUID()
        let vm = makeViewModel(initialConversationID: UUID())

        let savedModel = ModelSelection(provider: .codex, model: "gpt-5.4-mini", effort: .low)
        let drafts: [UUID: ThreadDraft] = [
            threadA: ThreadDraft(text: "Saved A", modelSelection: savedModel),
            threadB: ThreadDraft(text: "Saved B"),
        ]

        vm.restoreInitialConversation(threadA, drafts: drafts)
        #expect(vm.conversationID == threadA)
        #expect(vm.composer.draft == "Saved A")
        #expect(vm.composer.modelSelection == savedModel)

        vm.openConversation(threadB)
        #expect(vm.composer.draft == "Saved B")
    }

    @Test("WorkspaceStatus accurately flags available, missing, and non-directory folders without falling back to home")
    func flagsMissingAndNonDirectoryFolders() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-workspace-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let folderURL = tempDir.appendingPathComponent("project", isDirectory: true)
        let fileURL   = tempDir.appendingPathComponent("not-a-dir.txt", isDirectory: false)

        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: fileURL)

        #expect(WorkspaceStatus.evaluate(nil) == nil)
        #expect(WorkspaceStatus.evaluate(folderURL) == .available(folderURL.standardizedFileURL))
        #expect(WorkspaceStatus.evaluate(fileURL) == .notDirectory(fileURL.standardizedFileURL))

        try FileManager.default.removeItem(at: folderURL)
        let missingStatus = WorkspaceStatus.evaluate(folderURL)
        #expect(missingStatus == .missing(folderURL.standardizedFileURL))
        #expect(missingStatus?.isAvailable == false)
        #expect(missingStatus?.url != FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL)

        let sidebar = SidebarViewModel()
        let project = sidebar.addProject(from: folderURL)
        let thread  = sidebar.createThread(in: project.id, title: "Test")
        #expect(sidebar.workspaceStatus(for: project.id) == .missing(folderURL.standardizedFileURL))
        #expect(sidebar.workspaceStatus(forThread: thread.id) == .missing(folderURL.standardizedFileURL))
    }

    @Test("Sidebar restore preserves project folder paths verbatim even when moved or deleted")
    func sidebarRestoreDoesNotFallbackToHome() {
        let projectID = UUID()
        let threadID  = UUID()
        let movedPath = "/nonexistent/coco-moved-project-\(UUID().uuidString)"

        let snapshot = PersistedConversationSnapshot(
            projects: [
                .init(id: projectID, name: "Moved App", folderPath: movedPath, isExpanded: false),
            ],
            threads: [
                .init(id: threadID, projectID: projectID, title: "Old chat", status: .waiting, updatedAt: Date()),
            ],
            selectedThreadID: threadID,
            draftProjectID  : projectID
        )

        let sidebar = SidebarViewModel()
        sidebar.restore(from: snapshot)

        #expect(sidebar.projects.count == 1)
        #expect(sidebar.projects[0].folderURL?.path == movedPath)
        #expect(sidebar.expandedProjectIDs.isEmpty)
        #expect(sidebar.selectedThreadID == threadID)
        #expect(sidebar.draftProjectID == projectID)
        #expect(sidebar.workspaceStatus(for: projectID) == .missing(URL(fileURLWithPath: movedPath).standardizedFileURL))
    }

    @Test("A chat left before its first message is found again, unless nothing was in it", arguments: [true, false])
    func returnsToAnUnsentChat(hasFile: Bool) throws {
        let projectID = UUID()
        let threadID  = UUID()
        let newID     = UUID()
        let file      = MessageAttachment(name: "a.png", kind: .png, byteCount: 1, file: "a.png")
        let saved     = PersistedConversationSnapshot(
            projects   : [.init(id: projectID, name: "App", folderPath: "/nowhere", isExpanded: true)],
            threads    : [.init(id: threadID, projectID: projectID, title: "Old", status: .idle, updatedAt: Date())],
            newThreadID: newID,
            drafts     : [newID: ThreadDraft(attachments: hasFile ? [file] : [])]
        )
        let snapshot = try JSONDecoder().decode(
            PersistedConversationSnapshot.self,
            from: JSONEncoder().encode(saved)
        )

        let sidebar = SidebarViewModel()
        sidebar.restore(from: snapshot)
        #expect(sidebar.selectedThreadID == (hasFile ? nil : threadID))
        #expect(snapshot.unsentThreadID == (hasFile ? newID : nil))
    }
}
#endif
