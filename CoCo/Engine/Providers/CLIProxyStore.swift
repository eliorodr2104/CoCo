#if os(macOS)
import Foundation
import Observation

/// The person's CLIProxyAPI server: its settings, its key and what the last test said. It connects only when asked to.
@Observable
@MainActor
final class CLIProxyStore {

    private(set) var configuration = CLIProxyConfiguration()
    private(set) var state         = CLIProxyConnectionState.unconfigured
    /// Until then the settings shown are not the person's.
    private(set) var isLoaded      = false
    /// The key is being saved, moved or removed.
    private(set) var isChangingKey = false
    private(set) var keyError      : String?
    private(set) var saveError     : String?

    private let file    : CLIProxyConfigurationFile
    private let keychain: CLIProxyKeychain
    private let client  : CLIProxyClient

    @ObservationIgnored
    private var writes = SerialTasks()

    @ObservationIgnored
    private var probing: Task<Void, Never>?

    init(
        file    : CLIProxyConfigurationFile = CLIProxyConfigurationFile(),
        keychain: CLIProxyKeychain = CLIProxyKeychain(),
        client  : CLIProxyClient = CLIProxyClient()
    ) {
        self.file     = file
        self.keychain = keychain
        self.client   = client
    }

    func load() async {
        configuration = await file.load()
        state         = configuration.restingState
        isLoaded      = true
    }

    func setEnabled(_ isEnabled: Bool) {
        update { $0.isEnabled = isEnabled }
        forgetTest()
    }

    /// Takes a new address, or none when `text` is empty. A key saved for another server stays with that one.
    func setBaseURL(_ text: String) throws(CLIProxyEndpoint.Problem) {
        let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let address = isEmpty ? "" : try CLIProxyEndpoint(text).baseURL.absoluteString
        guard address != configuration.baseURLString else { return }

        update {
            $0.baseURLString = address
            $0.lastTestedAt  = nil
        }
        keyError = nil
        forgetTest()
    }

    // MARK: - API key

    /// Saves `text` as the key of the current server. False when it could not, and `keyError` tells why.
    @discardableResult
    func saveKey(_ text: String) async -> Bool {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // It becomes a header: a line break in it would start another one.
        guard !key.isEmpty, key.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) else {
            keyError = "An API key has no spaces, line breaks or special characters."
            return false
        }
        return await changeKey { _ in key }
    }

    /// The person agrees to give the key saved for another server to the current one.
    func moveKeyToCurrentServer() async {
        guard let earlier = configuration.strandedKeyOrigin else { return }

        await changeKey { keychain throws(KeychainSecretError) in try await keychain.key(for: earlier) }
    }

    func removeKey() async {
        guard !isChangingKey, let origin = configuration.keyOrigin else { return }

        isChangingKey = true
        defer { isChangingKey = false }
        keyError = nil
        guard await keychain.removeKey(for: origin) else {
            keyError = "The API key could not be removed from the macOS Keychain."
            return
        }
        update { $0.keyOrigin = nil }
        forgetTest()
        await finishWrites()
    }

    @discardableResult
    private func changeKey(
        to key: (CLIProxyKeychain) async throws(KeychainSecretError) -> String
    ) async -> Bool {
        guard !isChangingKey, let origin = configuration.endpoint?.origin else { return false }

        isChangingKey = true
        defer { isChangingKey = false }
        keyError = nil
        let earlier = configuration.keyOrigin
        do {
            try await keychain.save(key(keychain), for: origin)
        } catch {
            keyError = "The API key could not be saved in the macOS Keychain. \(error.localizedDescription)"
            return false
        }
        update { $0.keyOrigin = origin }
        forgetTest()
        await finishWrites()
        // Until the file is written it still names the earlier one.
        if let earlier, earlier != origin, saveError == nil {
            _ = await keychain.removeKey(for: earlier)
        }
        return true
    }

    // MARK: - Connection

    /// Asks the server for its models. A change of settings meanwhile makes the answer void.
    @discardableResult
    func probe() async -> CLIProxyConnectionState {
        forgetTest()
        guard state == .notTested, let endpoint = configuration.endpoint else { return state }

        state = .checking
        let task = Task { [client, keychain, hasKey = configuration.hasUsableKey] in
            let result: CLIProxyConnectionState
            do {
                let key = hasKey ? try await keychain.key(for: endpoint.origin) : nil
                guard !Task.isCancelled else { return }

                result = .connected(models: try await client.models(at: endpoint, key: key))
            } catch let error as KeychainSecretError {
                result = .failed(message: "The saved API key could not be read. \(error.localizedDescription)")
            } catch {
                result = .failed(message: error.localizedDescription)
            }
            guard !Task.isCancelled else { return }

            state = result
            update { $0.lastTestedAt = .now }
        }
        probing = task
        await task.value
        return state
    }

    private func forgetTest() {
        probing?.cancel()
        probing = nil
        state   = configuration.restingState
    }

    // MARK: - Persistence

    /// Waits for the saves under way.
    func finishWrites() async {
        await writes.finish()
    }

    private func update(_ change: (inout CLIProxyConfiguration) -> Void) {
        change(&configuration)
        writes.add { [weak self, file, configuration] in
            do {
                try await file.save(configuration)
                await self?.saved(nil)
            } catch {
                await self?.saved("These settings work until you quit CoCo, but could not be saved. \(error.localizedDescription)")
            }
        }
    }

    private func saved(_ error: String?) {
        saveError = error
    }
}
#endif
