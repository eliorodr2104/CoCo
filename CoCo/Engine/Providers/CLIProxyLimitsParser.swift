import Foundation

/// Typed adapter that parses CLIProxyAPI management responses (`v8` and `v0`) and upstream
/// provider quota payloads into CoCo's normalized limits models without leaking raw schemas to the UI.
nonisolated enum CLIProxyLimitsParser {

    struct RawAuthFile: Sendable, Hashable {
        let id                 : String
        let authIndex          : String
        let name               : String
        let provider           : String
        let label              : String?
        let email              : String?
        let account            : String?
        let accountType        : String?
        let projectID          : String?
        let status             : String
        let statusMessage      : String?
        let disabled           : Bool
        let unavailable        : Bool
        let nextRetryAfter     : Date?
        let requiresSignIn     : Bool
        let quotaBlocked       : Bool
        let recoveryStage      : String?
        let refreshErrorCode   : String?
        let refreshErrorMessage: String?
        let supportsQuota      : Bool
        let quotaPluginID      : String?
        let quotaProvider      : String?
        let chatgptAccountID   : String?
        let chatgptPlanType    : String?
        let organizationType   : String?
        let rateLimitTier      : String?
        let successCount       : Int?
        let failedCount        : Int?
        let quotaSignals       : [String: String]
        let modelQuotas        : [String: [String: String]]
    }

    struct ParsedAPICallResponse: Sendable, Hashable {
        let statusCode: Int
        let body      : String
    }

    // MARK: - Management Endpoints

    static func parseAuthFiles(from data: Data) -> [RawAuthFile]? {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              let files = root["files"]?.arrayValue else {
            return nil
        }
        return files.compactMap(parseAuthFile)
    }

    private static func parseAuthFile(_ entry: JSONValue) -> RawAuthFile? {
        guard entry.objectValue != nil else { return nil }
        let rawID = trimmed(entry["id"]) ?? trimmed(entry["name"]) ?? ""
        let rawIndex = trimmed(entry["auth_index"] ?? entry["authIndex"]) ?? rawID
        guard !rawID.isEmpty || !rawIndex.isEmpty else { return nil }

        let id = rawID.isEmpty ? rawIndex : rawID
        let authIndex = rawIndex.isEmpty ? id : rawIndex
        let name = trimmed(entry["name"]) ?? id
        let provider = (trimmed(entry["provider"]) ?? trimmed(entry["type"]) ?? "unknown").lowercased()
        let idToken = entry["id_token"]
        let refreshError = entry["refresh_error"]

        var signals: [String: String] = [:]
        if let rawSignals = entry["quota"]?["signals"]?.objectValue {
            for (key, value) in rawSignals {
                if let str = trimmed(value) {
                    signals[key] = str
                }
            }
        }

        var modelQuotas: [String: [String: String]] = [:]
        if let rawModels = entry["model_quotas"]?.objectValue {
            for (model, obs) in rawModels {
                if let rawSignals = obs["signals"]?.objectValue {
                    var mapped: [String: String] = [:]
                    for (key, value) in rawSignals {
                        if let str = trimmed(value) {
                            mapped[key] = str
                        }
                    }
                    if !mapped.isEmpty {
                        modelQuotas[model] = mapped
                    }
                }
            }
        }

        return RawAuthFile(
            id                 : id,
            authIndex          : authIndex,
            name               : name,
            provider           : provider,
            label              : trimmed(entry["label"]),
            email              : trimmed(entry["email"]),
            account            : trimmed(entry["account"]),
            accountType        : trimmed(entry["account_type"]),
            projectID          : trimmed(entry["project_id"]),
            status             : (trimmed(entry["status"]) ?? "").lowercased(),
            statusMessage      : trimmed(entry["status_message"]),
            disabled           : entry["disabled"]?.boolValue ?? false,
            unavailable        : entry["unavailable"]?.boolValue ?? false,
            nextRetryAfter     : parseDate(entry["next_retry_after"]),
            requiresSignIn     : entry["requires_sign_in"]?.boolValue ?? false,
            quotaBlocked       : entry["quota_blocked"]?.boolValue ?? false,
            recoveryStage      : trimmed(entry["recovery_stage"])?.lowercased(),
            refreshErrorCode   : trimmed(refreshError?["code"]),
            refreshErrorMessage: trimmed(refreshError?["message"]),
            supportsQuota      : entry["supports_quota"]?.boolValue ?? false,
            quotaPluginID      : trimmed(entry["quota_plugin_id"]),
            quotaProvider      : trimmed(entry["quota_provider"]),
            chatgptAccountID   : trimmed(idToken?["chatgpt_account_id"]),
            chatgptPlanType    : trimmed(idToken?["plan_type"]) ?? trimmed(idToken?["chatgpt_plan_type"]),
            organizationType   : trimmed(entry["organization_type"]),
            rateLimitTier      : trimmed(entry["rate_limit_tier"]),
            successCount       : nonNegativeInt(entry["success"]),
            failedCount        : nonNegativeInt(entry["failed"]),
            quotaSignals       : signals,
            modelQuotas        : modelQuotas
        )
    }

    static func parseRoutedModels(from data: Data) -> [String]? {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              let models = root["models"]?.arrayValue else {
            return nil
        }
        let ids = models.compactMap { trimmed($0["id"]) }
        return Array(Set(ids)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func parseRoutingStrategy(from data: Data) -> String? {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        return trimmed(root["strategy"])
    }

    static func parseAPICallResponse(from data: Data) -> ParsedAPICallResponse? {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              let statusCode = root["status_code"]?.intValue,
              let body = root["body"]?.stringValue else {
            return nil
        }
        return ParsedAPICallResponse(statusCode: statusCode, body: body)
    }

    // MARK: - Account Health Mapping

    static func mapAuthFileHealth(
        _ file: RawAuthFile,
        now   : Date = .now
    ) -> CLIProxyAccountHealth {
        if file.disabled || file.status == "disabled" {
            return .disabled
        }
        let message = file.statusMessage ?? file.refreshErrorMessage
        let lowered = (message ?? "").lowercased()
        let code = (file.refreshErrorCode ?? "").lowercased()

        if file.requiresSignIn
            || lowered.contains("unauthorized")
            || lowered.contains("token expired")
            || lowered.contains("invalid_grant")
            || lowered.contains("refresh token")
            || lowered.contains("authentication")
            || code == "unauthorized"
            || code == "invalid_grant" {
            return .authenticationFailure(reason: message.map { SecretRedaction.line($0) })
        }

        if file.quotaBlocked
            || file.recoveryStage == "quota_blocked"
            || lowered.contains("insufficient_quota")
            || lowered.contains("quota exceeded")
            || lowered.contains("quota_exhausted") {
            return .quotaExhausted(resetsAt: file.nextRetryAfter, reason: message.map { SecretRedaction.line($0) })
        }

        if lowered.contains("rate limit")
            || lowered.contains("rate_limit")
            || lowered.contains("too many requests")
            || lowered.contains("429")
            || file.status == "cooldown" {
            return .rateLimited(retryAfter: file.nextRetryAfter, reason: message.map { SecretRedaction.line($0) })
        }

        if file.unavailable {
            if let retry = file.nextRetryAfter, retry > now {
                return .temporarilyUnavailable(retryAfter: retry, reason: message.map { SecretRedaction.line($0) })
            }
            if file.status == "error" && (lowered.contains("unavailable") || lowered.contains("timeout") || lowered.contains("overloaded")) {
                return .temporarilyUnavailable(retryAfter: file.nextRetryAfter, reason: message.map { SecretRedaction.line($0) })
            }
            return .unknownError(reason: message.map { SecretRedaction.line($0) })
        }

        switch file.status {
        case "", "active", "ready", "ok":
            return .healthy
        case "error":
            return .unknownError(reason: message.map { SecretRedaction.line($0) })
        default:
            return .unknownError(reason: message.map { SecretRedaction.line($0) } ?? file.status)
        }
    }

    // MARK: - Upstream Provider Quota Parsers

    static func parseCodexUsage(
        from body : String,
        receivedAt: Date = .now,
        planHint  : String? = nil
    ) -> (plan: String?, windows: [CLIProxyQuotaWindow], limitReached: Bool)? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              root.objectValue != nil else {
            return nil
        }
        guard let rateLimit = root["rate_limit"] else {
            return nil
        }
        let plan = codexPlanDisplay(trimmed(root["plan_type"]) ?? planHint)
        let isMonthlyPlan = ["free", "go"].contains((trimmed(root["plan_type"]) ?? planHint ?? "").lowercased())
        let limitReached = rateLimit["limit_reached"]?.boolValue ?? false

        var windows: [CLIProxyQuotaWindow] = []
        if let primary = parseCodexWindow(
            rateLimit["primary_window"],
            id: "codex-primary",
            fallbackMinutes: isMonthlyPlan ? 30 * 24 * 60 : 5 * 60,
            receivedAt: receivedAt
        ) {
            windows.append(primary)
        }
        if let secondary = parseCodexWindow(
            rateLimit["secondary_window"],
            id: "codex-secondary",
            fallbackMinutes: 7 * 24 * 60,
            receivedAt: receivedAt
        ) {
            windows.append(secondary)
        }
        if let extras = root["additional_rate_limits"]?.arrayValue {
            for (index, item) in extras.enumerated() {
                let modelID = trimmed(item["limit_name"] ?? item["metered_feature"] ?? item["model"])
                guard let nested = item["rate_limit"]?["primary_window"] else { continue }
                if let window = parseCodexWindow(
                    nested,
                    id: "codex-extra-\(index)",
                    fallbackMinutes: 7 * 24 * 60,
                    receivedAt: receivedAt,
                    modelIDs: modelID.map { [$0] } ?? [],
                    labelOverride: modelID
                ) {
                    windows.append(window)
                }
            }
        }
        return (plan: plan, windows: windows, limitReached: limitReached)
    }

    private static func parseCodexWindow(
        _ value        : JSONValue?,
        id             : String,
        fallbackMinutes: Int,
        receivedAt     : Date,
        modelIDs       : [String] = [],
        labelOverride  : String? = nil
    ) -> CLIProxyQuotaWindow? {
        guard let value,
              let usedPercent = finiteDouble(value["used_percent"]) else {
            return nil
        }
        let durationSeconds = finiteDouble(value["limit_window_seconds"])
        let minutes = durationSeconds.map { max(1, Int(($0 / 60).rounded())) } ?? fallbackMinutes
        let kind: CLIProxyQuotaWindow.WindowKind = modelIDs.isEmpty ? windowKind(forMinutes: minutes) : .perModel
        let resetsAt: Date? = {
            if let explicit = parseDate(value["reset_at"]) { return explicit }
            if let delay = finiteDouble(value["reset_after_seconds"]), delay > 0 {
                return receivedAt.addingTimeInterval(delay)
            }
            return nil
        }()
        return CLIProxyQuotaWindow(
            id                   : id,
            kind                 : kind,
            label                : labelOverride ?? defaultLabel(for: kind),
            modelIDs             : modelIDs,
            usedFraction         : usedPercent / 100,
            windowDurationMinutes: minutes,
            resetsAt             : resetsAt
        )
    }

    static func parseClaudeUsage(from body: String) -> (plan: String?, windows: [CLIProxyQuotaWindow])? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              root.objectValue != nil else {
            return nil
        }
        let recognized = root["five_hour"] != nil || root["seven_day"] != nil
            || root["seven_day_opus"] != nil || root["seven_day_sonnet"] != nil
            || root["limits"] != nil || root["extra_usage"] != nil || root["spend"] != nil
        guard recognized else { return nil }

        var windows: [CLIProxyQuotaWindow] = []
        if let fiveHour = parseClaudeWindow(root["five_hour"], id: "five_hour", kind: .fiveHour, label: "5-hour", minutes: 300) {
            windows.append(fiveHour)
        }
        if let sevenDay = parseClaudeWindow(root["seven_day"], id: "seven_day", kind: .weekly, label: "Weekly", minutes: 10_080) {
            windows.append(sevenDay)
        }
        if let opus = parseClaudeWindow(root["seven_day_opus"], id: "seven_day_opus", kind: .perModel, label: "Opus weekly", minutes: 10_080, modelIDs: ["opus"]) {
            windows.append(opus)
        }
        if let sonnet = parseClaudeWindow(root["seven_day_sonnet"], id: "seven_day_sonnet", kind: .perModel, label: "Sonnet weekly", minutes: 10_080, modelIDs: ["sonnet"]) {
            windows.append(sonnet)
        }
        if let scoped = root["limits"]?.arrayValue {
            for limit in scoped {
                guard trimmed(limit["kind"]) == "weekly_scoped",
                      let modelName = trimmed(limit["scope"]?["model"]?["display_name"]),
                      let percent = finiteDouble(limit["percent"]) else {
                    continue
                }
                windows.append(CLIProxyQuotaWindow(
                    id                   : "seven_day_\(modelName.lowercased().replacingOccurrences(of: " ", with: "_"))",
                    kind                 : .perModel,
                    label                : modelName,
                    modelIDs             : [modelName],
                    usedFraction         : percent / 100,
                    windowDurationMinutes: 10_080,
                    resetsAt             : parseDate(limit["resets_at"])
                ))
            }
        }
        if let extra = root["extra_usage"], extra["is_enabled"]?.boolValue == true {
            let used = finiteDouble(extra["used_credits"])
            let limit = finiteDouble(extra["monthly_limit"])
            let fraction: Double? = {
                if let used, let limit, limit > 0 { return used / limit }
                return finiteDouble(extra["utilization"]).map { $0 / 100 }
            }()
            if fraction != nil || (used != nil && limit != nil) {
                windows.append(CLIProxyQuotaWindow(
                    id            : "monthly_spend",
                    kind          : .monthly,
                    label         : "Extra usage",
                    usedFraction  : fraction,
                    usedCount     : used,
                    remainingCount: (used != nil && limit != nil) ? max(0, (limit ?? 0) - (used ?? 0)) : nil,
                    totalCount    : limit,
                    unit          : .credits,
                    overageAllowed: false
                ))
            }
        }
        return (plan: "Claude Subscription", windows: windows)
    }

    private static func parseClaudeWindow(
        _ value : JSONValue?,
        id      : String,
        kind    : CLIProxyQuotaWindow.WindowKind,
        label   : String,
        minutes : Int,
        modelIDs: [String] = []
    ) -> CLIProxyQuotaWindow? {
        guard let value,
              let utilization = finiteDouble(value["utilization"]) else {
            return nil
        }
        return CLIProxyQuotaWindow(
            id                   : id,
            kind                 : kind,
            label                : label,
            modelIDs             : modelIDs,
            usedFraction         : utilization / 100,
            windowDurationMinutes: minutes,
            resetsAt             : parseDate(value["resets_at"])
        )
    }

    static func parseGrokUsage(from body: String) -> [CLIProxyQuotaWindow]? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              let config = root["config"],
              config.objectValue != nil else {
            return nil
        }
        let period = config["currentPeriod"]
        let periodType = trimmed(period?["type"])?
            .replacingOccurrences(of: "USAGE_PERIOD_TYPE_", with: "")
            .uppercased()
        let kind: CLIProxyQuotaWindow.WindowKind = switch periodType {
        case "DAILY":   .daily
        case "WEEKLY":  .weekly
        case "MONTHLY": .monthly
        default:        .other
        }
        let start = parseDate(period?["start"])
        let end = parseDate(period?["end"])
        let durationMinutes: Int? = {
            guard let start, let end, end > start else { return nil }
            return max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
        }()

        var usedPercent = finiteDouble(config["creditUsagePercent"])
        if usedPercent == nil, kind == .weekly || kind == .monthly, let start, let end, start < end {
            // Grok omits zero percentage while keeping the active subscription period.
            usedPercent = 0
        }
        guard let usedPercent else { return [] }

        let label = defaultLabel(for: kind)
        return [
            CLIProxyQuotaWindow(
                id                   : "grok-subscription",
                kind                 : kind,
                label                : label,
                usedFraction         : usedPercent / 100,
                windowDurationMinutes: durationMinutes,
                resetsAt             : end
            ),
        ]
    }

    static func parseAntigravityQuota(from body: String) -> [CLIProxyQuotaWindow]? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              root.objectValue != nil else {
            return nil
        }
        var windows: [CLIProxyQuotaWindow] = []
        if let groups = root["groups"]?.arrayValue {
            for group in groups {
                let groupName = trimmed(group["displayName"] ?? group["display_name"])
                for bucket in group["buckets"]?.arrayValue ?? [] {
                    if let window = parseQuotaBucket(bucket, groupName: groupName) {
                        windows.append(window)
                    }
                }
            }
        } else if let buckets = root["buckets"]?.arrayValue {
            for bucket in buckets {
                if let window = parseQuotaBucket(bucket, groupName: nil) {
                    windows.append(window)
                }
            }
        } else {
            return nil
        }
        return windows
    }

    static func parsePluginQuota(
        from body: String
    ) -> (plan: String?, windows: [CLIProxyQuotaWindow], metrics: [CLIProxyQuotaMetric])? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data),
              root.objectValue != nil else {
            return nil
        }
        let subscription = root["subscription"]
        let plan = trimmed(subscription?["plan"]) ?? trimmed(subscription?["tierName"] ?? subscription?["tier_name"])

        var windows: [CLIProxyQuotaWindow] = []
        for group in root["groups"]?.arrayValue ?? [] {
            let groupName = trimmed(group["displayName"] ?? group["display_name"])
            for bucket in group["buckets"]?.arrayValue ?? [] {
                if let window = parseQuotaBucket(bucket, groupName: groupName) {
                    windows.append(window)
                }
            }
        }

        var metrics: [CLIProxyQuotaMetric] = []
        for item in root["summary"]?.arrayValue ?? [] {
            guard let key = trimmed(item["key"]),
                  let label = trimmed(item["label"]),
                  let value = finiteDouble(item["value"]) else {
                continue
            }
            metrics.append(CLIProxyQuotaMetric(
                key     : key,
                label   : label,
                value   : value,
                unit    : trimmed(item["unit"]),
                currency: trimmed(item["currency"])
            ))
        }

        guard plan != nil || !windows.isEmpty || !metrics.isEmpty else { return nil }
        return (plan: plan, windows: windows, metrics: metrics)
    }

    private static func parseQuotaBucket(
        _ bucket : JSONValue,
        groupName: String?
    ) -> CLIProxyQuotaWindow? {
        guard bucket.objectValue != nil else { return nil }
        let rawWindow = trimmed(bucket["window"] ?? bucket["bucketId"] ?? bucket["bucket_id"]) ?? "quota"
        let resetRaw = parseDate(bucket["resetTime"] ?? bucket["reset_time"] ?? bucket["resets_at"])
        let remainingRaw = finiteDouble(bucket["remainingFraction"] ?? bucket["remaining_fraction"])
        let remainingCount = finiteDouble(bucket["remaining_requests"] ?? bucket["remaining_tokens"] ?? bucket["remainingAmount"] ?? bucket["remaining_amount"])
        let totalCount = finiteDouble(bucket["total_requests"] ?? bucket["total_tokens"] ?? bucket["totalAmount"] ?? bucket["total_amount"])
        let usedCount = finiteDouble(bucket["used_requests"] ?? bucket["used_tokens"] ?? bucket["usedAmount"] ?? bucket["used_amount"])

        let unit: CLIProxyQuotaWindow.QuotaUnit? = {
            if bucket["remaining_requests"] != nil || bucket["total_requests"] != nil || bucket["used_requests"] != nil {
                return .requests
            }
            if bucket["remaining_tokens"] != nil || bucket["total_tokens"] != nil || bucket["used_tokens"] != nil {
                return .tokens
            }
            return nil
        }()

        // Proto3 omits numeric zero: if remainingFraction is absent while resetTime is present and no counts exist,
        // treat remainingFraction as 0 only when the payload is an explicit Cloud Code bucket with resetTime.
        let resolvedRemaining: Double? = {
            if let remainingRaw { return max(0, min(1, remainingRaw)) }
            if totalCount == nil && usedCount == nil && remainingCount == nil && resetRaw != nil {
                return 0
            }
            return nil
        }()

        guard resolvedRemaining != nil || remainingCount != nil || totalCount != nil || usedCount != nil else {
            return nil
        }

        // Suppress synthetic rolling reset timers on completely untouched buckets (remaining == 1.0).
        let resetsAt = (resolvedRemaining ?? 0) >= 1.0 ? nil : resetRaw

        let kind = classifyWindowKind(label: rawWindow)
        let duration = durationMinutes(for: kind, rawLabel: rawWindow)
        let label = groupName.map { "\($0) · \(trimmed(bucket["description"]) ?? displayWindowLabel(rawWindow))" }
            ?? trimmed(bucket["description"])
            ?? displayWindowLabel(rawWindow)
        let id = [groupName, trimmed(bucket["bucketId"] ?? bucket["bucket_id"]) ?? rawWindow]
            .compactMap { $0 }
            .joined(separator: ":")
            .lowercased()

        return CLIProxyQuotaWindow(
            id                   : id,
            kind                 : kind,
            label                : label,
            modelIDs             : [],
            remainingFraction    : resolvedRemaining,
            usedCount            : usedCount,
            remainingCount       : remainingCount,
            totalCount           : totalCount,
            unit                 : unit,
            windowDurationMinutes: duration,
            resetsAt             : resetsAt
        )
    }

    // MARK: - Aggregation

    static func summarize(
        accounts: [CLIProxyAccountLimits],
        at now  : Date = .now
    ) -> CLIProxyLimitsSummary {
        var usable = 0
        var rateLimited = 0
        var quotaExhausted = 0
        var authFailures = 0
        var tempUnavailable = 0
        var disabled = 0
        var unknownErrors = 0
        var waitingForReset = 0
        var resetCandidates: [Date] = []

        var capacitySamples: [Double] = []
        var reqRemainingSum = 0.0
        var reqTotalSum = 0.0
        var hasReqRemaining = false
        var hasReqTotal = false
        var tokRemainingSum = 0.0
        var tokTotalSum = 0.0
        var hasTokRemaining = false
        var hasTokTotal = false

        var groupedWindows: [String: (kind: CLIProxyQuotaWindow.WindowKind, label: String, minutes: Int?, used: [Double], resets: [Date])] = [:]

        for account in accounts {
            switch account.health {
            case .healthy:
                usable += 1
            case .rateLimited:
                rateLimited += 1
            case .quotaExhausted:
                quotaExhausted += 1
            case .authenticationFailure:
                authFailures += 1
            case .temporarilyUnavailable:
                tempUnavailable += 1
            case .disabled:
                disabled += 1
            case .unknownError:
                unknownErrors += 1
            }

            if account.health.isUsable(at: now), account.health.category != .healthy {
                usable += 1
            }

            let hasFutureExhaustedWindow = account.windows.contains { $0.isExhausted(at: now) }
            if account.health.isWaitingForReset(at: now) || hasFutureExhaustedWindow {
                waitingForReset += 1
                if let reset = account.earliestResetAt, reset > now {
                    resetCandidates.append(reset)
                }
            }

            if account.health.category != .disabled, let remaining = account.primaryRemainingFraction {
                capacitySamples.append(remaining)
            }

            for window in account.windows {
                if window.unit == .requests {
                    if let r = window.remainingCount { reqRemainingSum += r; hasReqRemaining = true }
                    if let t = window.totalCount { reqTotalSum += t; hasReqTotal = true }
                } else if window.unit == .tokens {
                    if let r = window.remainingCount { tokRemainingSum += r; hasTokRemaining = true }
                    if let t = window.totalCount { tokTotalSum += t; hasTokTotal = true }
                }

                if let used = window.usedFraction,
                   window.kind != .perModel {
                    let key = "\(window.kind.rawValue):\(window.windowDurationMinutes ?? 0)"
                    var entry = groupedWindows[key] ?? (
                        kind: window.kind,
                        label: defaultLabel(for: window.kind),
                        minutes: window.windowDurationMinutes,
                        used: [],
                        resets: []
                    )
                    entry.used.append(used)
                    if let reset = window.resetsAt {
                        entry.resets.append(reset)
                    }
                    groupedWindows[key] = entry
                }
            }
        }

        let capacity: Double? = capacitySamples.isEmpty
            ? nil
            : capacitySamples.reduce(0, +) / Double(capacitySamples.count)

        let pooled = groupedWindows
            .map { key, entry -> CLIProxyLimitsSummary.PooledWindow in
                let meanUsed = entry.used.reduce(0, +) / Double(entry.used.count)
                return CLIProxyLimitsSummary.PooledWindow(
                    id                   : key,
                    kind                 : entry.kind,
                    label                : entry.label,
                    accountCount         : entry.used.count,
                    usedFraction         : meanUsed,
                    remainingFraction    : max(0, min(1, 1 - meanUsed)),
                    windowDurationMinutes: entry.minutes,
                    earliestResetAt      : entry.resets.min()
                )
            }
            .sorted {
                if $0.kind.sortOrder != $1.kind.sortOrder {
                    return $0.kind.sortOrder < $1.kind.sortOrder
                }
                return ($0.windowDurationMinutes ?? 0) < ($1.windowDurationMinutes ?? 0)
            }

        return CLIProxyLimitsSummary(
            totalAccounts                : accounts.count,
            usableAccounts               : usable,
            rateLimitedAccounts          : rateLimited,
            quotaExhaustedAccounts       : quotaExhausted,
            authenticationFailureAccounts: authFailures,
            temporarilyUnavailableAccounts: tempUnavailable,
            disabledAccounts             : disabled,
            unknownErrorAccounts         : unknownErrors,
            waitingForResetAccounts      : waitingForReset,
            earliestResetAt              : resetCandidates.min(),
            availableCapacityFraction    : capacity,
            remainingRequests            : hasReqRemaining ? reqRemainingSum : nil,
            totalRequests                : hasReqTotal ? reqTotalSum : nil,
            remainingTokens              : hasTokRemaining ? tokRemainingSum : nil,
            totalTokens                  : hasTokTotal ? tokTotalSum : nil,
            pooledWindows                : pooled
        )
    }

    // MARK: - Helpers

    static func parseDate(_ value: JSONValue?) -> Date? {
        guard let value else { return nil }
        if let seconds = value.doubleValue, seconds.isFinite, seconds > 0 {
            return Date(timeIntervalSince1970: seconds)
        }
        guard let text = trimmed(value) else { return nil }
        if let seconds = Double(text), seconds.isFinite, seconds > 0 {
            return Date(timeIntervalSince1970: seconds)
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    private static func trimmed(_ value: JSONValue?) -> String? {
        guard let text = value?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return text
    }

    private static func finiteDouble(_ value: JSONValue?) -> Double? {
        if let number = value?.doubleValue, number.isFinite {
            return number
        }
        if let text = trimmed(value), let parsed = Double(text), parsed.isFinite {
            return parsed
        }
        return nil
    }

    private static func nonNegativeInt(_ value: JSONValue?) -> Int? {
        value?.intValue.flatMap { $0 >= 0 ? $0 : nil }
    }

    private static func windowKind(forMinutes minutes: Int) -> CLIProxyQuotaWindow.WindowKind {
        switch minutes {
        case ...360:       .fiveHour
        case ...1_500:     .daily
        case ...11_520:    .weekly
        case ...46_080:    .monthly
        default:           .other
        }
    }

    private static func classifyWindowKind(label: String) -> CLIProxyQuotaWindow.WindowKind {
        let lower = label.lowercased()
        if lower.contains("5h") || lower.contains("five") || lower.contains("session") {
            return .fiveHour
        }
        if lower.contains("day") || lower.contains("daily") || lower.contains("24h") {
            return .daily
        }
        if lower.contains("week") || lower.contains("7d") {
            return .weekly
        }
        if lower.contains("month") || lower.contains("30d") {
            return .monthly
        }
        return .other
    }

    private static func durationMinutes(
        for kind: CLIProxyQuotaWindow.WindowKind,
        rawLabel: String
    ) -> Int? {
        switch kind {
        case .fiveHour: 300
        case .daily:    1_440
        case .weekly:   10_080
        case .monthly:  43_200
        case .perModel, .other:
            rawLabel.lowercased().contains("5h") ? 300 : nil
        }
    }

    private static func defaultLabel(for kind: CLIProxyQuotaWindow.WindowKind) -> String {
        switch kind {
        case .fiveHour: "5-hour"
        case .daily:    "Daily"
        case .weekly:   "Weekly"
        case .monthly:  "Monthly"
        case .perModel: "Model limit"
        case .other:    "Limit"
        }
    }

    private static func displayWindowLabel(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("5h") { return "5-hour" }
        if lower.contains("weekly") || lower.contains("7d") { return "Weekly" }
        if lower.contains("daily") || lower.contains("24h") { return "Daily" }
        if lower.contains("monthly") || lower.contains("30d") { return "Monthly" }
        return raw
    }

    private static func codexPlanDisplay(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        switch raw.lowercased() {
        case "free":       return "Free"
        case "go":         return "Go"
        case "plus":       return "Plus"
        case "pro":        return "Pro"
        case "team":       return "Team"
        case "enterprise": return "Enterprise"
        default:           return raw.capitalized
        }
    }
}
