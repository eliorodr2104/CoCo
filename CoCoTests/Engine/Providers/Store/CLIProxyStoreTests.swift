#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Its own folder, a made up Keychain and stub servers: nothing of this Mac is read or written.
@MainActor
final class CLIProxyStoreTests {

    private static let key = "sk-test-9f3a"

    private let folder   = FileManager.default.temporaryDirectory.appending(path: "coco-cliproxy-\(UUID().uuidString)")
    private let keychain = FakeKeychain()

    private var url: URL { folder.appending(path: "cli-proxy.json") }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// With `savesFile`, a test ends only once its writes are done: a late one would bring the folder back.
    private func launch(
        savesFile: Bool = false,
        keychain : FakeKeychain? = nil
    ) async -> CLIProxyStore {
        let store = CLIProxyStore(
            file    : CLIProxyConfigurationFile(fileURL: savesFile ? url : nil),
            keychain: (keychain ?? self.keychain).keychain,
            client  : StubServer.client()
        )
        await store.load()
        return store
    }

    private func keys(sentTo server: StubServer) -> [String?] {
        server.requests.map { $0.value(forHTTPHeaderField: "Authorization") }
    }

    // MARK: - Settings

    @Test("Nothing is on, asked or written before the person does something")
    func firstLaunch() async {
        let store = await launch(savesFile: true)
        #expect(store.configuration == CLIProxyConfiguration())
        #expect(!store.configuration.isEnabled)
        #expect(store.state == .unconfigured)
        #expect(await store.probe() == .unconfigured)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test("Settings come back at the next launch, in a private file without the key")
    func roundTrip() async throws {
        let server = StubServer(models: ["a"])
        let store  = await launch(savesFile: true)
        try store.setBaseURL(server.address + "/v1/")
        store.setEnabled(true)
        #expect(await store.saveKey(" \(Self.key)\n"))
        #expect(await store.probe() == .connected(models: [CLIProxyModel(id: "a")]))
        await store.finishWrites()
        #expect(store.saveError == nil)

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
        #expect(try !String(contentsOf: url, encoding: .utf8).contains(Self.key))

        let next = await launch(savesFile: true)
        #expect(next.configuration.isEnabled)
        #expect(next.configuration.baseURLString == server.address)
        #expect(next.configuration.hasUsableKey)
        #expect(next.configuration.lastTestedAt != nil)
        // It is not asked again by itself.
        #expect(next.state == .notTested)
        #expect(server.requests.count == 1)
    }

    @Test("A file that cannot be read is kept aside")
    func unreadableFile() async throws {
        let garbage = Data("{ half a file".utf8)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try garbage.write(to: url)

        let store = await launch(savesFile: true)
        #expect(store.configuration == CLIProxyConfiguration())
        store.setEnabled(true)
        await store.finishWrites()

        let files  = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let backup = try #require(files.first { $0.lastPathComponent.contains(".corrupt-") })
        #expect(try Data(contentsOf: backup) == garbage)
        #expect(await launch(savesFile: true).configuration.isEnabled)
    }

    @Test("Settings that cannot be saved still work, and it is told")
    func unsavedSettings() async throws {
        try Data().write(to: folder)
        let store = await launch(savesFile: true)
        store.setEnabled(true)
        await store.finishWrites()
        #expect(store.configuration.isEnabled)
        #expect(store.saveError != nil)
    }

    @Test("A refused address changes nothing")
    func refusedAddress() async throws {
        let store = await launch()
        try store.setBaseURL("http://localhost:8317")
        #expect(throws: CLIProxyEndpoint.Problem.insecureRemote) { try store.setBaseURL("http://example.com") }
        #expect(store.configuration.baseURLString == "http://localhost:8317")

        try store.setBaseURL(" ")
        #expect(store.state == .unconfigured)
    }

    @Test("An unsafe address written into the file is not used")
    func editedFile() async throws {
        let file = CLIProxyConfigurationFile(fileURL: url)
        try await file.save(CLIProxyConfiguration(isEnabled: true, baseURLString: "http://example.com", keyOrigin: "http://example.com:80"))
        let store = await launch(savesFile: true)
        #expect(!store.configuration.hasUsableKey)
        guard case .failed = await store.probe() else {
            Issue.record("Asked an unsafe server")
            return
        }
    }

    // MARK: - Connection

    @Test("The state follows the switch, the server and its answers")
    func states() async throws {
        let server = StubServer(models: ["a"])
        let store  = await launch()
        try store.setBaseURL(server.address)
        #expect(store.state == .disabled)
        #expect(await store.probe() == .disabled)
        #expect(server.requests.isEmpty)

        store.setEnabled(true)
        #expect(store.state == .notTested)
        #expect(await store.probe() == .connected(models: [CLIProxyModel(id: "a")]))

        server.reply(.answer(status: 500))
        #expect(await store.probe() == .failed(message: CLIProxyError.http(status: 500).localizedDescription))

        store.setEnabled(false)
        #expect(store.state == .disabled)
    }

    @Test("An answer that comes after the settings changed is void")
    func staleAnswer() async throws {
        let server = StubServer(.silence)
        let store  = await launch()
        try store.setBaseURL(server.address)
        store.setEnabled(true)

        let probe = Task { await store.probe() }
        while server.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(store.state == .checking)

        store.setEnabled(false)
        #expect(await probe.value == .disabled)
        #expect(store.configuration.lastTestedAt == nil)
    }

    // MARK: - API key

    @Test("A key is not sent to another server until the person agrees")
    func keyStaysWithItsServer() async throws {
        let first  = StubServer(models: ["a"])
        let second = StubServer(models: ["b"])
        let store  = await launch()
        store.setEnabled(true)
        try store.setBaseURL(first.address)
        await store.saveKey(Self.key)
        await store.probe()

        // Another port is another server too.
        for address in [second.address, first.address + ":8443"] {
            try store.setBaseURL(address)
            #expect(!store.configuration.hasUsableKey)
            #expect(store.configuration.strandedKeyOrigin == first.address + ":443")
            await store.probe()
        }
        #expect(keys(sentTo: second) == [nil])
        #expect(keys(sentTo: first) == ["Bearer \(Self.key)", nil])

        // Another path is the same server.
        try store.setBaseURL(first.address + "/team")
        #expect(store.configuration.hasUsableKey)

        try store.setBaseURL(second.address)
        await store.moveKeyToCurrentServer()
        #expect(store.configuration.strandedKeyOrigin == nil)
        await store.probe()
        #expect(keys(sentTo: second) == [nil, "Bearer \(Self.key)"])
        #expect(keychain.contents == [CLIProxyKeychain.ref(for: second.address + ":443"): Self.key])
    }

    @Test("A file edited to name another server does not get the key there")
    func editedOrigin() async throws {
        let server = StubServer(models: ["a"])
        let store  = await launch(savesFile: true)
        try store.setBaseURL("https://first.test")
        await store.saveKey(Self.key)

        var edited = store.configuration
        edited.isEnabled     = true
        edited.baseURLString = server.address
        edited.keyOrigin     = server.address + ":443"
        try await CLIProxyConfigurationFile(fileURL: url).save(edited)

        let next   = await launch(savesFile: true)
        let result = await next.probe()
        await next.finishWrites()
        guard case .failed = result else {
            Issue.record("Went on without its key")
            return
        }
        #expect(server.requests.isEmpty)
    }

    @Test("A new key replaces the one of the earlier server")
    func newKey() async throws {
        let store = await launch(savesFile: true)
        try store.setBaseURL("https://first.test")
        await store.saveKey(Self.key)
        try store.setBaseURL("https://second.test")
        await store.saveKey("sk-other")
        #expect(keychain.contents == [CLIProxyKeychain.ref(for: "https://second.test:443"): "sk-other"])

        await store.removeKey()
        #expect(keychain.contents.isEmpty)
        #expect(await launch(savesFile: true).configuration.keyOrigin == nil)
    }

    @Test("A key that is no header value is refused", arguments: ["", "  ", "a b", "a\r\nX-Evil: 1", "chiàve"])
    func malformedKey(_ text: String) async throws {
        let store = await launch()
        try store.setBaseURL("https://first.test")
        #expect(await !store.saveKey(text))
        #expect(store.keyError != nil)
        #expect(keychain.contents.isEmpty)
    }

    @Test("What the Keychain refuses or lost is told, and nothing is sent without the key")
    func keychainFailures() async throws {
        let refused = await launch(keychain: FakeKeychain(allowsSaves: false))
        try refused.setBaseURL("https://first.test")
        #expect(await !refused.saveKey(Self.key))
        #expect(refused.keyError != nil)
        #expect(refused.configuration.keyOrigin == nil)

        let server = StubServer(models: ["a"])
        let store  = await launch()
        store.setEnabled(true)
        try store.setBaseURL(server.address)
        await store.saveKey(Self.key)
        keychain.forgetAll()
        guard case .failed = await store.probe() else {
            Issue.record("Went on without its key")
            return
        }
        #expect(server.requests.isEmpty)
    }
}
#endif
