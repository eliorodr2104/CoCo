#if os(macOS)
import Foundation
import Observation

/// One server chats can go to: its settings, its key and what the last test said. It connects only when asked to.
@Observable
@MainActor
final class CLIProxyStore {

    let kind: APIProfileKind

    private(set) var configuration = CLIProxyConfiguration()
    private(set) var state         = CLIProxyConnectionState.unconfigured
    /// Until then the settings shown are not the person's.
    private(set) var isLoaded      = false
    /// The key is being saved, moved or removed.
    private(set) var isChangingKey = false
    private(set) var keyError      : String?
    private(set) var managementKeyError: String?
    private(set) var saveError     : String?
    private(set) var healthReport  : CLIProxyHealthReport?
    private(set) var limitsState   = CLIProxyLimitsLoadState.idle

    private let file        : CLIProxyConfigurationFile
    private var keychain    : CLIProxyKeychain
    private let client      : CLIProxyClient
    private let limitsReader: CLIProxyLimitsReader

    /// Told, in order, of the settings once they are read and of every change that matters to a chat. A key that was
    /// replaced is one too, though the settings are the same.
    @ObservationIgnored
    var onChange: (@Sendable (CLIProxyConfiguration) async -> Void)?

    @ObservationIgnored
    private var writes = SerialTasks()

    @ObservationIgnored
    private var probing: Task<Void, Never>?

    @ObservationIgnored
    private(set) var pollingTask: Task<Void, Never>?

    /// Grows with each question about limits, and when their server or key changes: only the last answer counts.
    @ObservationIgnored
    private var limitsRequest = 0

    static let limitsPollingInterval: Duration = .seconds(5 * 60)

    init(
        kind        : APIProfileKind = .cliProxy,
        file        : CLIProxyConfigurationFile = CLIProxyConfigurationFile(),
        keychain    : CLIProxyKeychain = CLIProxyKeychain(),
        client      : CLIProxyClient = CLIProxyClient(),
        limitsReader: CLIProxyLimitsReader = CLIProxyLimitsReader()
    ) {
        self.kind         = kind
        self.file         = file
        self.keychain     = keychain
        self.client       = client
        self.limitsReader = limitsReader
        self.keychain.scope = kind.keychainScope
    }

    /// Another profile, which keeps its settings beside this one's.
    func sibling(_ kind: APIProfileKind) -> CLIProxyStore {
        CLIProxyStore(kind: kind, file: file.sibling(for: kind), keychain: keychain, client: client, limitsReader: limitsReader)
    }

    func load() async {
        configuration = await file.load()
        state         = configuration.restingState
        isLoaded      = true
        await onChange?(configuration)
    }

    func setRunner(_ runner: APIRunner) {
        guard runner != configuration.usedRunner else { return }

        update { $0.runner = runner }
    }

    func setEnabled(_ isEnabled: Bool) {
        update { $0.isEnabled = isEnabled }
        forgetTest()
        if !isEnabled {
            stopLimitsPolling()
            forgetLimits()
        }
    }

    /// Chats go to the server over HTTP and not through `usedRunner`.
    func setConnectsDirectly(_ connectsDirectly: Bool) {
        guard connectsDirectly != configuration.isDirect else { return }
        update { $0.connectsDirectly = connectsDirectly }
    }

    func setRoutingStrategy(_ strategy: CLIProxyRoutingStrategy) {
        guard strategy != configuration.effectiveRoutingStrategy else { return }
        update { $0.routingStrategy = strategy }
    }

    func setFixedAccountID(_ id: String?) {
        let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        guard normalized != configuration.fixedAccountID else { return }
        update { $0.fixedAccountID = normalized }
    }

    func setPrefersStreaming(_ prefersStreaming: Bool) {
        guard prefersStreaming != configuration.effectivePrefersStreaming else { return }
        update { $0.prefersStreaming = prefersStreaming }
    }

    func setRequestTimeout(_ seconds: Double) {
        let bounded = min(max(seconds.isFinite ? seconds : 120, 5), 600)
        guard bounded != configuration.effectiveTimeoutSeconds else { return }
        update { $0.requestTimeoutSeconds = bounded }
    }

    func setMaxRetries(_ count: Int) {
        let bounded = min(max(count, 0), 5)
        guard bounded != configuration.effectiveMaxRetries else { return }
        update { $0.maxRetryAttempts = bounded }
    }

    func setExportEnvKeyToCLIs(_ export: Bool) {
        guard export != configuration.effectiveExportEnvKeyToCLIs else { return }
        update { $0.exportEnvKeyToCLIs = export }
    }

    // MARK: - Pool Accounts

    func addAccount(label: String, baseURLString: String) throws(CLIProxyEndpoint.Problem) -> CLIProxyAccount {
        let endpoint = try CLIProxyEndpoint(baseURLString)
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = CLIProxyAccount(
            id           : UUID().uuidString,
            label        : cleanLabel.isEmpty ? (endpoint.baseURL.host() ?? "Account") : cleanLabel,
            baseURLString: endpoint.baseURL.absoluteString
        )
        update { config in
            var list = config.effectiveAccounts
            list.append(account)
            config.accounts = list
        }
        return account
    }

    func setAccountEnabled(_ id: String, isEnabled: Bool) {
        update { config in
            var list = config.effectiveAccounts
            guard let index = list.firstIndex(where: { $0.id == id }) else { return }
            list[index].isEnabled = isEnabled
            config.accounts = list
        }
    }

    /// Goes only once its key is gone from the Keychain; else nothing would tell of the key left there.
    func removeAccount(_ id: String) async {
        if id != CLIProxyAccount.primaryID {
            await removeAccountKey(for: id)
            guard configuration.effectiveAccounts.first(where: { $0.id == id })?.keyOrigin == nil else { return }
        }
        update { config in
            var list = config.effectiveAccounts
            list.removeAll { $0.id == id }
            config.accounts = list.isEmpty ? nil : list
            if config.fixedAccountID == id {
                config.fixedAccountID = nil
            }
        }
    }

    @discardableResult
    func saveAccountKey(_ text: String, for accountID: String) async -> Bool {
        if accountID == CLIProxyAccount.primaryID {
            return await saveKey(text)
        }
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidHeaderKey(key) else {
            keyError = "An API key has no spaces, line breaks or special characters."
            return false
        }
        guard !isChangingKey,
              let account = configuration.effectiveAccounts.first(where: { $0.id == accountID }),
              let origin = account.endpoint?.origin else { return false }

        isChangingKey = true
        defer { isChangingKey = false }
        keyError = nil
        var scoped = keychain
        scoped.scope = account.keychainScope(for: kind)
        do {
            try await scoped.save(key, for: origin)
        } catch {
            keyError = "The API key could not be saved in the macOS Keychain. \(error.localizedDescription)"
            return false
        }
        update { config in
            var list = config.effectiveAccounts
            if let index = list.firstIndex(where: { $0.id == accountID }) {
                list[index].keyOrigin = origin
                config.accounts = list
            }
        }
        await finishWrites()
        return true
    }

    func removeAccountKey(for accountID: String) async {
        if accountID == CLIProxyAccount.primaryID {
            await removeKey()
            return
        }
        guard !isChangingKey,
              let account = configuration.effectiveAccounts.first(where: { $0.id == accountID }),
              let origin = account.keyOrigin else { return }

        isChangingKey = true
        defer { isChangingKey = false }
        keyError = nil
        var scoped = keychain
        scoped.scope = account.keychainScope(for: kind)
        guard await scoped.removeKey(for: origin) else {
            keyError = "The API key could not be removed from the macOS Keychain."
            return
        }
        update { config in
            var list = config.effectiveAccounts
            if let index = list.firstIndex(where: { $0.id == accountID }) {
                list[index].keyOrigin = nil
                config.accounts = list
            }
        }
        await finishWrites()
    }

    /// Takes a new address, or none when `text` is empty. A key saved for another server stays with that one.
    func setBaseURL(_ text: String) throws(CLIProxyEndpoint.Problem) {
        let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let address = isEmpty ? "" : try CLIProxyEndpoint(text).baseURL.absoluteString
        guard address != configuration.baseURLString else { return }

        update {
            $0.baseURLString = address
            $0.lastTestedAt  = nil
            $0.modelIDs      = nil
        }
        keyError           = nil
        managementKeyError = nil
        healthReport       = nil
        // The management key was given for the earlier server.
        stopLimitsPolling()
        forgetLimits()
        forgetTest()
    }

    // MARK: - API key

    private var managementKeychain: CLIProxyKeychain {
        var copy = keychain
        copy.scope = "\(kind.keychainScope)-mgmt"
        return copy
    }

    private static func isValidHeaderKey(_ key: String) -> Bool {
        !key.isEmpty && key.utf8.allSatisfy { (0x21...0x7E).contains($0) }
    }

    /// Saves `text` as the key of the current server. False when it could not, and `keyError` tells why.
    @discardableResult
    func saveKey(_ text: String) async -> Bool {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // It becomes a header: a line break in it would start another one.
        guard Self.isValidHeaderKey(key) else {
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

    // MARK: - Management Key (Limits & Usage)

    @discardableResult
    func saveManagementKey(_ text: String) async -> Bool {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidHeaderKey(key) else {
            managementKeyError = "A management key has no spaces, line breaks or special characters."
            return false
        }
        guard !isChangingKey, let origin = configuration.endpoint?.origin else { return false }

        isChangingKey = true
        defer { isChangingKey = false }
        managementKeyError = nil
        let earlier = configuration.managementKeyOrigin
        do {
            try await managementKeychain.save(key, for: origin)
        } catch {
            managementKeyError = "The management key could not be saved in the macOS Keychain. \(error.localizedDescription)"
            return false
        }
        update(isForChats: false) { $0.managementKeyOrigin = origin }
        await finishWrites()
        if let earlier, earlier != origin, saveError == nil {
            _ = await managementKeychain.removeKey(for: earlier)
        }
        await refreshLimits(force: true)
        return true
    }

    func moveManagementKeyToCurrentServer() async {
        guard let earlier = configuration.strandedManagementKeyOrigin,
              let origin = configuration.endpoint?.origin,
              !isChangingKey else { return }
        isChangingKey = true
        defer { isChangingKey = false }
        managementKeyError = nil
        do {
            let key = try await managementKeychain.key(for: earlier)
            try await managementKeychain.save(key, for: origin)
        } catch {
            managementKeyError = "The management key could not be moved in the macOS Keychain. \(error.localizedDescription)"
            return
        }
        update(isForChats: false) { $0.managementKeyOrigin = origin }
        await finishWrites()
        if earlier != origin, saveError == nil {
            _ = await managementKeychain.removeKey(for: earlier)
        }
        await refreshLimits(force: true)
    }

    func removeManagementKey() async {
        guard !isChangingKey, let origin = configuration.managementKeyOrigin else { return }
        isChangingKey = true
        defer { isChangingKey = false }
        managementKeyError = nil
        guard await managementKeychain.removeKey(for: origin) else {
            managementKeyError = "The management key could not be removed from the macOS Keychain."
            return
        }
        stopLimitsPolling()
        update(isForChats: false) { $0.managementKeyOrigin = nil }
        forgetLimits()
        await limitsReader.clearCache(for: origin)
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

    // MARK: - Connection, Health & Limits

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
            update(isForChats: false) {
                $0.lastTestedAt = .now
                if case .connected(let models) = result { $0.modelIDs = models.map(\.id) }
            }
        }
        probing = task
        await task.value
        return state
    }

    /// Runs `/healthz` + `/v1/models` check without leaking credentials. A change of server meanwhile makes it void.
    @discardableResult
    func runHealthCheck() async -> CLIProxyHealthReport? {
        guard configuration.isEnabled, let endpoint = configuration.endpoint else { return nil }
        let key: String? = if configuration.hasUsableKey {
            try? await keychain.key(for: endpoint.origin)
        } else {
            nil
        }
        let report = await client.healthCheck(at: endpoint, key: key)
        let discovered = report.isHealthy ? try? await client.models(at: endpoint, key: key) : nil
        guard configuration.isEnabled, configuration.endpoint == endpoint else { return nil }

        if let discovered, !discovered.isEmpty {
            state = .connected(models: discovered)
            update(isForChats: false) {
                $0.lastTestedAt = .now
                $0.modelIDs = discovered.map(\.id)
            }
        }
        let snapshot = limitsState.snapshot
        healthReport = CLIProxyHealthReport(
            isHealthy            : report.isHealthy,
            healthzReachable     : report.healthzReachable,
            modelsCount          : report.modelsCount,
            latencyMs            : report.latencyMs,
            managementAPIVersion : snapshot?.managementVersion,
            serverRoutingStrategy: snapshot?.serverRoutingStrategy,
            checkedAt            : report.checkedAt,
            errorMessage         : report.errorMessage
        )
        return healthReport
    }

    /// Refreshes account limits directly from CLIProxyAPI when a management key is saved for the current endpoint.
    func refreshLimits(force: Bool = false) async {
        guard kind == .cliProxy,
              configuration.isInUse,
              let endpoint = configuration.endpoint,
              configuration.hasUsableManagementKey else {
            return
        }

        limitsRequest += 1
        let request  = limitsRequest
        let previous = limitsState.snapshot
        limitsState = .loading(previous: previous)

        let managementKey: String
        do {
            managementKey = try await managementKeychain.key(for: endpoint.origin)
        } catch {
            guard request == limitsRequest else { return }

            limitsState = .failed(
                message    : "The management key could not be read from Keychain. \(error.localizedDescription)",
                isAuthError: true,
                previous   : previous
            )
            return
        }

        let snapshot = await limitsReader.fetch(
            at           : endpoint,
            managementKey: managementKey,
            force        : force
        )
        guard request == limitsRequest else { return }

        if snapshot.error != nil, snapshot.accounts.isEmpty {
            limitsState = .failed(
                message    : snapshot.error ?? "Unable to load limits from CLIProxyAPI.",
                isAuthError: snapshot.isAuthError,
                previous   : previous
            )
        } else {
            limitsState = .loaded(snapshot)
            if (configuration.modelIDs ?? []).isEmpty {
                let derived = Array(Set(snapshot.accounts.compactMap(\.routedModels).joined()))
                    .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                if !derived.isEmpty {
                    update(isForChats: false) { $0.modelIDs = derived }
                }
            }
        }
    }

    /// Asks for the limits now and every 5 minutes, until the management key is refused: CLIProxyAPI shuts an address
    /// out for half an hour after a few wrong ones.
    func startLimitsPolling() {
        guard kind == .cliProxy,
              configuration.isInUse,
              configuration.hasUsableManagementKey else {
            stopLimitsPolling()
            return
        }
        guard pollingTask == nil else { return }

        pollingTask = Task { [weak self] in
            repeat {
                await self?.refreshLimits()
                guard !Task.isCancelled else { return }
                guard self?.limitsState.isAuthError == false else {
                    self?.pollingTask = nil
                    return
                }
            } while (try? await Task.sleep(for: Self.limitsPollingInterval)) != nil
        }
    }

    func stopLimitsPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    private func forgetLimits() {
        limitsRequest += 1
        limitsState    = .idle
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

    /// `isForChats` is false for what the test found: the tools under way go on as they are.
    private func update(
        isForChats: Bool = true,
        _ change  : (inout CLIProxyConfiguration) -> Void
    ) {
        change(&configuration)
        writes.add { [weak self, file, configuration, onChange = isForChats ? onChange : nil] in
            do {
                try await file.save(configuration)
                await self?.saved(nil)
            } catch {
                await self?.saved("These settings work until you quit CoCo, but could not be saved. \(error.localizedDescription)")
            }
            // Last, as it can wait for a tool to end.
            await onChange?(configuration)
        }
    }

    private func saved(_ error: String?) {
        saveError = error
    }
}
#endif
