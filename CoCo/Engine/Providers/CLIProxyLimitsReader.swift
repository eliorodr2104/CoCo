#if os(macOS)
import Foundation

/// Retrieves account limits, quota windows, usage counters, and routing state directly from
/// CLIProxyAPI's management API (`v8` with automatic `v0` fallback on 404/405).
actor CLIProxyLimitsReader {

    static let minimumAutomaticInterval: TimeInterval = 5 * 60
    static let maximumAnswerSize = 2 * 1024 * 1024
    static let maxConcurrentAccountProbes = 8

    private let session          : URLSession
    private let diagnostics      : ProviderDiagnosticsStore
    private var negotiatedVersion: [String: CLIProxyManagementAPIVersion] = [:]
    private var lastSnapshot     : [String: CLIProxyLimitsSnapshot] = [:]
    private var lastAttempt      : [String: Date] = [:]
    private var inFlight         : [String: Task<CLIProxyLimitsSnapshot, Never>] = [:]

    init(
        session    : URLSession = CLIProxyClient.makeSession(timeout: 15),
        diagnostics: ProviderDiagnosticsStore = ProviderDiagnosticsStore()
    ) {
        self.session     = session
        self.diagnostics = diagnostics
    }

    func cachedSnapshot(for origin: String) -> CLIProxyLimitsSnapshot? {
        lastSnapshot[origin]
    }

    func clearCache(for origin: String? = nil) {
        if let origin {
            lastSnapshot.removeValue(forKey: origin)
            lastAttempt.removeValue(forKey: origin)
            negotiatedVersion.removeValue(forKey: origin)
        } else {
            lastSnapshot.removeAll()
            lastAttempt.removeAll()
            negotiatedVersion.removeAll()
        }
    }

    func fetch(
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        force        : Bool = false,
        now          : Date = .now
    ) async -> CLIProxyLimitsSnapshot {
        let origin = endpoint.origin
        if !force,
           let last = lastAttempt[origin],
           now.timeIntervalSince(last) < Self.minimumAutomaticInterval,
           let cached = lastSnapshot[origin] {
            return cached
        }
        if let running = inFlight[origin] {
            return await running.value
        }

        lastAttempt[origin] = now
        let previous = lastSnapshot[origin]
        let versionHint = negotiatedVersion[origin]

        let task = Task<CLIProxyLimitsSnapshot, Never> {
            let result = await self.performFetch(
                at           : endpoint,
                managementKey: managementKey,
                versionHint  : versionHint,
                previous     : previous,
                now          : now
            )
            return result
        }
        inFlight[origin] = task
        let snapshot = await task.value
        inFlight.removeValue(forKey: origin)

        if let version = snapshot.managementVersion {
            negotiatedVersion[origin] = version
        }
        lastSnapshot[origin] = snapshot
        return snapshot
    }

    private func performFetch(
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        versionHint  : CLIProxyManagementAPIVersion?,
        previous     : CLIProxyLimitsSnapshot?,
        now          : Date
    ) async -> CLIProxyLimitsSnapshot {
        let origin = endpoint.origin
        let listed: (version: CLIProxyManagementAPIVersion, files: [CLIProxyLimitsParser.RawAuthFile])
        do {
            listed = try await listAuthFiles(at: endpoint, managementKey: managementKey, preferred: versionHint)
        } catch {
            let isAuth = if case .unauthorized = error { true } else { false }
            let message = error.localizedDescription
            await recordDiagnostic(kind: "management/credentials", outcome: isAuth ? "auth_error" : "failed")
            if let previous, !previous.accounts.isEmpty, !isAuth {
                let staleAccounts = previous.accounts.map { account in
                    CLIProxyAccountLimits(
                        id            : account.id,
                        authIndex     : account.authIndex,
                        providerKey   : account.providerKey,
                        displayName   : account.displayName,
                        email         : account.email,
                        plan          : account.plan,
                        workspaceID   : account.workspaceID,
                        health        : account.health,
                        routedModels  : account.routedModels,
                        windows       : account.windows,
                        metrics       : account.metrics,
                        availability  : account.availability,
                        checkedAt     : account.checkedAt,
                        lastGoodAt    : account.lastGoodAt ?? account.checkedAt,
                        nextRetryAfter: account.nextRetryAfter,
                        successCount  : account.successCount,
                        failedCount   : account.failedCount,
                        isStaleReading: true
                    )
                }
                return CLIProxyLimitsSnapshot(
                    endpointOrigin       : origin,
                    managementVersion    : previous.managementVersion,
                    serverRoutingStrategy: previous.serverRoutingStrategy,
                    accounts             : staleAccounts,
                    summary              : CLIProxyLimitsParser.summarize(accounts: staleAccounts, at: now),
                    fetchedAt            : previous.fetchedAt,
                    error                : message,
                    isAuthError          : false
                )
            }
            return CLIProxyLimitsSnapshot(
                endpointOrigin       : origin,
                managementVersion    : versionHint,
                serverRoutingStrategy: nil,
                accounts             : [],
                summary              : CLIProxyLimitsParser.summarize(accounts: [], at: now),
                fetchedAt            : now,
                error                : message,
                isAuthError          : isAuth
            )
        }

        let version = listed.version
        let routingStrategy = await fetchRoutingStrategy(at: endpoint, managementKey: managementKey, version: version)
        let accounts = await fetchAccountLimits(
            files        : listed.files,
            at           : endpoint,
            managementKey: managementKey,
            version      : version,
            previous     : previous,
            now          : now
        )
        let summary = CLIProxyLimitsParser.summarize(accounts: accounts, at: now)
        await recordDiagnostic(kind: "management/limits", outcome: "ok_\(version.rawValue)_\(accounts.count)")
        return CLIProxyLimitsSnapshot(
            endpointOrigin       : origin,
            managementVersion    : version,
            serverRoutingStrategy: routingStrategy,
            accounts             : accounts,
            summary              : summary,
            fetchedAt            : now,
            error                : nil,
            isAuthError          : false
        )
    }

    private func listAuthFiles(
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        preferred    : CLIProxyManagementAPIVersion?
    ) async throws(CLIProxyError) -> (version: CLIProxyManagementAPIVersion, files: [CLIProxyLimitsParser.RawAuthFile]) {
        let candidates: [CLIProxyManagementAPIVersion] = preferred == .v0 ? [.v0, .v8] : [.v8, .v0]
        var lastError: CLIProxyError = .managementUnavailable(status: nil)

        for (index, version) in candidates.enumerated() {
            let url = endpoint.managementURL(version: version, path: version.credentialsPath)
            do throws(CLIProxyError) {
                let data = try await sendManagementRequest(url: url, method: "GET", managementKey: managementKey, body: nil)
                guard let parsed = CLIProxyLimitsParser.parseAuthFiles(from: data) else {
                    throw .invalidResponse
                }
                return (version: version, files: parsed)
            } catch {
                lastError = error
                let canFallback: Bool = switch error {
                case .http(let status): status == 404 || status == 405
                case .managementUnavailable(let status): status == 404 || status == 405
                default: false
                }
                if index == 0 && canFallback {
                    continue
                }
                throw error
            }
        }
        throw lastError
    }

    private func fetchRoutingStrategy(
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion
    ) async -> String? {
        let strategyPath = version.routingStrategyPath ?? CLIProxyManagementAPIVersion.v0.routingStrategyPath
        guard let strategyPath else { return nil }
        let strategyVersion: CLIProxyManagementAPIVersion = version.routingStrategyPath != nil ? version : .v0
        let url = endpoint.managementURL(version: strategyVersion, path: strategyPath)
        guard let data = try? await sendManagementRequest(url: url, method: "GET", managementKey: managementKey, body: nil, timeoutOverride: 2) else {
            return nil
        }
        return CLIProxyLimitsParser.parseRoutingStrategy(from: data)
    }

    private func fetchAccountLimits(
        files        : [CLIProxyLimitsParser.RawAuthFile],
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion,
        previous     : CLIProxyLimitsSnapshot?,
        now          : Date
    ) async -> [CLIProxyAccountLimits] {
        var results = Array<CLIProxyAccountLimits?>(repeating: nil, count: files.count)
        let batchSize = Self.maxConcurrentAccountProbes
        var startIndex = 0
        while startIndex < files.count {
            let endIndex = min(startIndex + batchSize, files.count)
            await withTaskGroup(of: (Int, CLIProxyAccountLimits).self) { group in
                for index in startIndex..<endIndex {
                    let file = files[index]
                    let prior = previous?.accounts.first {
                        $0.id == file.id && $0.providerKey == file.provider
                            && $0.email == file.email && $0.workspaceID == file.chatgptAccountID
                    }
                    group.addTask {
                        let account = await self.probeAccount(
                            file         : file,
                            at           : endpoint,
                            managementKey: managementKey,
                            version      : version,
                            previous     : prior,
                            now          : now
                        )
                        return (index, account)
                    }
                }
                for await (index, account) in group {
                    results[index] = account
                }
            }
            startIndex = endIndex
        }
        return results.compactMap { $0 }
    }

    private func probeAccount(
        file         : CLIProxyLimitsParser.RawAuthFile,
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion,
        previous     : CLIProxyAccountLimits?,
        now          : Date
    ) async -> CLIProxyAccountLimits {
        let baseHealth = CLIProxyLimitsParser.mapAuthFileHealth(file, now: now)
        let displayName = file.email ?? file.label ?? file.account ?? file.name
            .replacingOccurrences(of: ".json", with: "", options: [.caseInsensitive])
        let routedModels = await fetchRoutedModels(
            for          : file,
            at           : endpoint,
            managementKey: managementKey,
            version      : version
        )

        if baseHealth.category == .disabled {
            return CLIProxyAccountLimits(
                id            : file.id,
                authIndex     : file.authIndex,
                providerKey   : file.provider,
                displayName   : displayName,
                email         : file.email,
                plan          : file.chatgptPlanType,
                workspaceID   : file.chatgptAccountID,
                health        : .disabled,
                routedModels  : routedModels,
                windows       : [],
                metrics       : [],
                availability  : .unavailable(reason: "Account is disabled."),
                checkedAt     : now,
                lastGoodAt    : previous?.lastGoodAt,
                nextRetryAfter: nil,
                successCount  : file.successCount,
                failedCount   : file.failedCount,
                isStaleReading: false
            )
        }

        // Try CLIProxyAPI's built-in / plugin quota endpoint first when advertised.
        if file.supportsQuota,
           let quotaPath = version.quotaFetchPath(pluginID: file.quotaPluginID) {
            if let plugin = await fetchPluginQuota(
                path         : quotaPath,
                authIndex    : file.authIndex,
                at           : endpoint,
                managementKey: managementKey,
                version      : version
            ) {
                let health = refineHealth(baseHealth, windows: plugin.windows, limitReached: false, now: now)
                return CLIProxyAccountLimits(
                    id            : file.id,
                    authIndex     : file.authIndex,
                    providerKey   : file.provider,
                    displayName   : displayName,
                    email         : file.email,
                    plan          : plugin.plan ?? file.chatgptPlanType,
                    workspaceID   : file.chatgptAccountID,
                    health        : health,
                    routedModels  : routedModels,
                    windows       : plugin.windows,
                    metrics       : plugin.metrics,
                    availability  : .available,
                    checkedAt     : now,
                    lastGoodAt    : now,
                    nextRetryAfter: file.nextRetryAfter,
                    successCount  : file.successCount,
                    failedCount   : file.failedCount,
                    isStaleReading: false
                )
            }
        }

        // Provider-specific upstream quota probe via management api-call ($TOKEN$).
        let probeOutcome = await probeUpstreamQuota(
            for          : file,
            at           : endpoint,
            managementKey: managementKey,
            version      : version,
            now          : now
        )

        switch probeOutcome {
        case .loaded(let plan, let windows, let metrics, let limitReached):
            let health = refineHealth(baseHealth, windows: windows, limitReached: limitReached, now: now)
            return CLIProxyAccountLimits(
                id            : file.id,
                authIndex     : file.authIndex,
                providerKey   : file.provider,
                displayName   : displayName,
                email         : file.email,
                plan          : plan ?? file.chatgptPlanType ?? file.rateLimitTier,
                workspaceID   : file.chatgptAccountID,
                health        : health,
                routedModels  : routedModels,
                windows       : windows,
                metrics       : metrics,
                availability  : .available,
                checkedAt     : now,
                lastGoodAt    : now,
                nextRetryAfter: file.nextRetryAfter,
                successCount  : file.successCount,
                failedCount   : file.failedCount,
                isStaleReading: false
            )

        case .authError(let reason):
            return CLIProxyAccountLimits(
                id            : file.id,
                authIndex     : file.authIndex,
                providerKey   : file.provider,
                displayName   : displayName,
                email         : file.email,
                plan          : previous?.plan ?? file.chatgptPlanType,
                workspaceID   : file.chatgptAccountID,
                health        : .authenticationFailure(reason: reason),
                routedModels  : routedModels,
                windows       : [],
                metrics       : [],
                availability  : .authError(reason: reason),
                checkedAt     : now,
                lastGoodAt    : previous?.lastGoodAt,
                nextRetryAfter: file.nextRetryAfter,
                successCount  : file.successCount,
                failedCount   : file.failedCount,
                isStaleReading: false
            )

        case .failed(let reason):
            // Retain last good reading explicitly marked stale when upstream temporarily fails.
            if let previous, !previous.windows.isEmpty, (file.email != nil || file.chatgptAccountID != nil) {
                return CLIProxyAccountLimits(
                    id            : file.id,
                    authIndex     : file.authIndex,
                    providerKey   : file.provider,
                    displayName   : displayName,
                    email         : file.email,
                    plan          : previous.plan ?? file.chatgptPlanType,
                    workspaceID   : file.chatgptAccountID,
                    health        : baseHealth,
                    routedModels  : routedModels,
                    windows       : previous.windows,
                    metrics       : previous.metrics,
                    availability  : .unavailable(reason: reason),
                    checkedAt     : previous.checkedAt,
                    lastGoodAt    : previous.lastGoodAt ?? previous.checkedAt,
                    nextRetryAfter: file.nextRetryAfter,
                    successCount  : file.successCount,
                    failedCount   : file.failedCount,
                    isStaleReading: true
                )
            }
            return CLIProxyAccountLimits(
                id            : file.id,
                authIndex     : file.authIndex,
                providerKey   : file.provider,
                displayName   : displayName,
                email         : file.email,
                plan          : file.chatgptPlanType ?? file.rateLimitTier,
                workspaceID   : file.chatgptAccountID,
                health        : baseHealth,
                routedModels  : routedModels,
                windows       : [],
                metrics       : [],
                availability  : .unavailable(reason: reason),
                checkedAt     : now,
                lastGoodAt    : nil,
                nextRetryAfter: file.nextRetryAfter,
                successCount  : file.successCount,
                failedCount   : file.failedCount,
                isStaleReading: false
            )

        case .unsupported:
            // Never drop accounts whose upstream provider has no built-in quota endpoint.
            return CLIProxyAccountLimits(
                id            : file.id,
                authIndex     : file.authIndex,
                providerKey   : file.provider,
                displayName   : displayName,
                email         : file.email,
                plan          : file.chatgptPlanType ?? file.rateLimitTier,
                workspaceID   : file.chatgptAccountID,
                health        : baseHealth,
                routedModels  : routedModels,
                windows       : [],
                metrics       : [],
                availability  : .unavailable(reason: "Provider \"\(file.provider)\" does not expose a quota endpoint."),
                checkedAt     : now,
                lastGoodAt    : nil,
                nextRetryAfter: file.nextRetryAfter,
                successCount  : file.successCount,
                failedCount   : file.failedCount,
                isStaleReading: false
            )
        }
    }

    private enum ProbeOutcome {
        case loaded(plan: String?, windows: [CLIProxyQuotaWindow], metrics: [CLIProxyQuotaMetric], limitReached: Bool)
        case authError(String)
        case failed(String)
        case unsupported
    }

    private func probeUpstreamQuota(
        for file     : CLIProxyLimitsParser.RawAuthFile,
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion,
        now          : Date
    ) async -> ProbeOutcome {
        switch file.provider {
        case "codex":
            var headers: [String: String] = [
                "Authorization": "Bearer $TOKEN$",
                "Content-Type" : "application/json",
                "OpenAI-Beta"  : "codex-1",
                "Originator"   : "Codex Desktop",
            ]
            if let accountID = file.chatgptAccountID {
                headers["Chatgpt-Account-Id"] = accountID
            }
            let response = await sendAPICall(
                authIndex    : file.authIndex,
                method       : "GET",
                targetURL    : "https://chatgpt.com/backend-api/wham/usage",
                headers      : headers,
                body         : nil,
                at           : endpoint,
                managementKey: managementKey,
                version      : version
            )
            return decodeUpstreamResponse(response) { body in
                guard let parsed = CLIProxyLimitsParser.parseCodexUsage(from: body, receivedAt: now, planHint: file.chatgptPlanType) else {
                    return nil
                }
                return .loaded(plan: parsed.plan, windows: parsed.windows, metrics: [], limitReached: parsed.limitReached)
            }

        case "claude":
            let headers: [String: String] = [
                "Authorization" : "Bearer $TOKEN$",
                "anthropic-beta": "oauth-2025-04-20",
                "User-Agent"    : "claude-code/2.1.273",
            ]
            let response = await sendAPICall(
                authIndex    : file.authIndex,
                method       : "GET",
                targetURL    : "https://api.anthropic.com/api/oauth/usage",
                headers      : headers,
                body         : nil,
                at           : endpoint,
                managementKey: managementKey,
                version      : version
            )
            return decodeUpstreamResponse(response) { body in
                guard let parsed = CLIProxyLimitsParser.parseClaudeUsage(from: body) else { return nil }
                return .loaded(plan: parsed.plan, windows: parsed.windows, metrics: [], limitReached: false)
            }

        case "xai":
            let headers: [String: String] = [
                "Authorization"        : "Bearer $TOKEN$",
                "x-xai-token-auth"     : "xai-grok-cli",
                "x-grok-client-version": "1.0.77",
                "User-Agent"           : "grok-cli/1.0.77",
            ]
            let response = await sendAPICall(
                authIndex    : file.authIndex,
                method       : "GET",
                targetURL    : "https://cli-chat-proxy.grok.com/v1/billing?format=credits",
                headers      : headers,
                body         : nil,
                at           : endpoint,
                managementKey: managementKey,
                version      : version
            )
            return decodeUpstreamResponse(response) { body in
                guard let windows = CLIProxyLimitsParser.parseGrokUsage(from: body) else { return nil }
                return .loaded(plan: nil, windows: windows, metrics: [], limitReached: false)
            }

        case "antigravity", "gemini", "gemini-cli":
            let headers: [String: String] = [
                "Authorization": "Bearer $TOKEN$",
                "Content-Type" : "application/json",
            ]
            let bodyJSON: String = {
                if let project = file.projectID,
                   let encoded = try? JSONEncoder().encode(JSONValue.object(["project": .string(project)])),
                   let string = String(data: encoded, encoding: .utf8) {
                    return string
                }
                return "{}"
            }()
            let response = await sendAPICall(
                authIndex    : file.authIndex,
                method       : "POST",
                targetURL    : "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary",
                headers      : headers,
                body         : bodyJSON,
                at           : endpoint,
                managementKey: managementKey,
                version      : version
            )
            return decodeUpstreamResponse(response) { body in
                guard let windows = CLIProxyLimitsParser.parseAntigravityQuota(from: body) else { return nil }
                return .loaded(plan: nil, windows: windows, metrics: [], limitReached: false)
            }

        default:
            return .unsupported
        }
    }

    private func decodeUpstreamResponse(
        _ result: Result<CLIProxyLimitsParser.ParsedAPICallResponse, CLIProxyError>,
        parse   : (String) -> ProbeOutcome?
    ) -> ProbeOutcome {
        switch result {
        case .failure(let error):
            return .failed(error.localizedDescription)
        case .success(let upstream):
            switch upstream.statusCode {
            case 200..<300:
                return parse(upstream.body) ?? .failed("Unexpected quota response format.")
            case 401, 403:
                return .authError("Upstream refused the account credentials (HTTP \(upstream.statusCode)).")
            case 429:
                return .failed("Upstream is rate-limiting quota checks (HTTP 429).")
            default:
                return .failed("Upstream quota check failed (HTTP \(upstream.statusCode)).")
            }
        }
    }

    private func fetchPluginQuota(
        path         : String,
        authIndex    : String,
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion
    ) async -> (plan: String?, windows: [CLIProxyQuotaWindow], metrics: [CLIProxyQuotaMetric])? {
        let url = endpoint.managementURL(version: version, path: path)
        let body = try? JSONEncoder().encode(JSONValue.object(["auth_index": .string(authIndex)]))
        guard let data = try? await sendManagementRequest(url: url, method: "POST", managementKey: managementKey, body: body),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return CLIProxyLimitsParser.parsePluginQuota(from: text)
    }

    private func fetchRoutedModels(
        for file     : CLIProxyLimitsParser.RawAuthFile,
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion
    ) async -> [String]? {
        let url = endpoint.managementURL(
            version   : version,
            path      : version.credentialModelsPath,
            queryItems: [URLQueryItem(name: "name", value: file.id)]
        )
        guard let data = try? await sendManagementRequest(url: url, method: "GET", managementKey: managementKey, body: nil, timeoutOverride: 2) else {
            return nil
        }
        return CLIProxyLimitsParser.parseRoutedModels(from: data)
    }

    private func sendAPICall(
        authIndex    : String,
        method       : String,
        targetURL    : String,
        headers      : [String: String],
        body         : String?,
        at endpoint  : CLIProxyEndpoint,
        managementKey: String,
        version      : CLIProxyManagementAPIVersion
    ) async -> Result<CLIProxyLimitsParser.ParsedAPICallResponse, CLIProxyError> {
        let url = endpoint.managementURL(version: version, path: version.apiCallPath)
        var payload: [String: JSONValue] = [
            "auth_index": .string(authIndex),
            "method"    : .string(method),
            "url"       : .string(targetURL),
            "header"    : .object(headers.mapValues(JSONValue.string)),
        ]
        if let body {
            payload["data"] = .string(body)
        }
        guard let encoded = try? JSONEncoder().encode(JSONValue.object(payload)) else {
            return .failure(.invalidResponse)
        }
        do {
            let data = try await sendManagementRequest(url: url, method: "POST", managementKey: managementKey, body: encoded)
            guard let parsed = CLIProxyLimitsParser.parseAPICallResponse(from: data) else {
                return .failure(.invalidResponse)
            }
            return .success(parsed)
        } catch {
            return .failure(error)
        }
    }

    private func sendManagementRequest(
        url            : URL,
        method         : String,
        managementKey  : String,
        body           : Data?,
        timeoutOverride: TimeInterval? = nil
    ) async throws(CLIProxyError) -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        if let timeoutOverride {
            request.timeoutInterval = timeoutOverride
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(managementKey)", forHTTPHeaderField: "Authorization")
        request.setValue(managementKey, forHTTPHeaderField: "X-Management-Key")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        do {
            let (bytes, response) = try await session.bytes(for: request, delegate: RedirectRefusal())
            defer { bytes.task.cancel() }

            guard let http = response as? HTTPURLResponse else {
                throw CLIProxyError.invalidResponse
            }
            switch http.statusCode {
            case 200..<300: break
            case 300..<400: throw CLIProxyError.redirected
            case 401, 403:  throw CLIProxyError.unauthorized(status: http.statusCode, sentKey: true)
            case 404, 405:  throw CLIProxyError.managementUnavailable(status: http.statusCode)
            default:        throw CLIProxyError.http(status: http.statusCode)
            }
            guard response.expectedContentLength <= Self.maximumAnswerSize else {
                throw CLIProxyError.tooLarge
            }
            var data = Data()
            for try await byte in bytes {
                try Task.checkCancellation()
                guard data.count < Self.maximumAnswerSize else { throw CLIProxyError.tooLarge }
                data.append(byte)
            }
            return data
        } catch let error as CLIProxyError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch let error as URLError where error.code == .timedOut {
            throw .timedOut
        } catch {
            throw .unreachable((error as? URLError)?.code ?? .unknown)
        }
    }

    private func refineHealth(
        _ base      : CLIProxyAccountHealth,
        windows     : [CLIProxyQuotaWindow],
        limitReached: Bool,
        now         : Date
    ) -> CLIProxyAccountHealth {
        guard base.category == .healthy else { return base }
        if limitReached || windows.contains(where: { $0.isExhausted(at: now) }) {
            let earliest = windows.filter { $0.isExhausted(at: now) }.compactMap(\.resetsAt).min()
            return .quotaExhausted(resetsAt: earliest, reason: "Quota window reached 100%.")
        }
        return base
    }

    private func recordDiagnostic(kind: String, outcome: String) async {
        await diagnostics.record(ProviderDiagnosticEvent(
            provider       : .cliProxy,
            phase          : .request,
            direction      : .incoming,
            kind           : kind,
            outcome        : outcome,
            withheldContent: true
        ))
    }
}
#endif
