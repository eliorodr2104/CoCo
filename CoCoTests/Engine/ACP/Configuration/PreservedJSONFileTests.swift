#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Unreadable files are kept")
struct PreservedJSONFileTests {

    private static let garbage = Data("[{ half a file".utf8)

    /// Writes garbage where a store keeps its file, lets it load and save, and returns what is left in the folder.
    private func keepsGarbage(
        named name: String,
        _ use     : (URL) async throws -> Void
    ) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preserved-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(name)
        try Self.garbage.write(to: url)

        try await use(url)

        let files   = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let backups = files.filter { $0.lastPathComponent.contains(".corrupt-") }
        #expect(backups.count == 1)
        #expect(try backups.first.map { try Data(contentsOf: $0) } == Self.garbage)
        #expect(try Data(contentsOf: url) != Self.garbage)
    }

    @Test("Permission rules")
    func permissionRules() async throws {
        try await keepsGarbage(named: "permission-rules.json") { url in
            let policy = ProviderPermissionPolicy(storageURL: url)
            await policy.load()
            await policy.recordRule(
                ProviderPermissionRule(provider: .codex, projectPath: "/p", toolKind: .execute, matchTitle: "ls", targets: ["ls"], decision: .deny)
            )
            let reloaded = ProviderPermissionPolicy(storageURL: url)
            await reloaded.load()
            #expect(await reloaded.allRules().map(\.decision) == [.deny])
        }
    }

    @Test("MCP servers")
    func servers() async throws {
        try await keepsGarbage(named: "mcp-servers.json") { url in
            let store = MCPServerStore(fileURL: url)
            #expect(await store.load().global.isEmpty)
            try await store.save(global: [], project: [:])
        }
    }

    @Test("Usage")
    func usage() async throws {
        try await keepsGarbage(named: "usage.json") { url in
            let ledger = UsageLedger(fileURL: url)
            try await ledger.record(provider: .codex, model: nil, seconds: 1, failed: false, usage: nil)
            #expect(await UsageLedger(fileURL: url).days().count == 1)
        }
    }

    @Test("Appearance and onboarding")
    func appearance() async throws {
        try await keepsGarbage(named: "onboarding-state.json") { url in
            let services = AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: nil),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                stateURL         : url
            )
            services.persistDeviceAppearanceAndEditor()
        }
    }

    @Test("Preferences")
    func preferences() async throws {
        try await keepsGarbage(named: "preferences.json") { url in
            let store = PreferencesStore(fileURL: url)
            _ = await store.load()
            #expect(await store.didRecoverFromMalformedFile())
            try await store.saveApp(AppPreferences())
        }
    }

    @Test("Shortcuts")
    func shortcuts() async throws {
        try await keepsGarbage(named: "shortcuts.json") { url in
            let store = ShortcutBindingsStore(fileURL: url)
            #expect(await store.load() == ShortcutBindingsStore.defaults)
            _ = try await store.resetAll()
        }
    }

    @Test("Agent profiles")
    func profiles() async throws {
        try await keepsGarbage(named: "provider-profiles.json") { url in
            let store   = ProviderProfileStore(fileURL: url)
            let profile = ProviderProfile(provider: .codex, bridge: .acp, executable: "mine")
            #expect(await store.loadOverrides().isEmpty)
            try await store.saveOverrides([.codex: profile])
            #expect(await ProviderProfileStore(fileURL: url).loadOverrides() == [.codex: profile])
        }
    }

    @Test("Only this account can read the chats, also those an earlier version left open")
    func chatsArePrivate() async throws {
        let files  = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("coco-preserved-\(UUID().uuidString)", isDirectory: true)
        defer { try? files.removeItem(at: folder) }
        let url = folder.appendingPathComponent("conversations.json")
        func mode() throws -> Int? { try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int }

        try await DurableConversationStore(storageURL: url).save(.empty)
        #expect(try mode() == 0o600)
        #expect(try files.contentsOfDirectory(atPath: folder.path) == ["conversations.json"])

        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        let store = DurableConversationStore(storageURL: url)
        #expect(await !store.load().didRecoverFromMalformed)
        #expect(try mode() == 0o600)
        try await store.save(.empty)
        #expect(try mode() == 0o600)
    }

    @Test("A file that reads well is only written")
    func readableFile() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preserved-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var file = PreservedJSONFile(url: folder.appendingPathComponent("a.json"))
        #expect(file.read([Int].self) == nil)
        try file.write([1])
        #expect(file.read([Int].self) == [1])
        #expect(!file.hasUnreadableCopy)
        #expect(file.read([Int].self, isKnown: { _ in false }) == nil)
        #expect(file.hasUnreadableCopy)
    }
}
#endif
