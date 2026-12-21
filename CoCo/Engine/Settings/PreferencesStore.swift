import Foundation

/// Persists device-level `ConversationPreferences` and per-project overrides atomically as JSON (`COCO-008`).
actor PreferencesStore {

    nonisolated struct ResolvedPreferences: Sendable, Hashable {
        let preferredProvider: ResolvedSetting<ModelProvider?>
        let opensToolSteps: ResolvedSetting<Bool>
        let showsTimes: ResolvedSetting<Bool>
        let sendsWithCommandReturn: ResolvedSetting<Bool>
        let bodyPointSize: ResolvedSetting<Double>
        let fontFamily: ResolvedSetting<String>

        var effectivePreferences: ConversationPreferences {
            ConversationPreferences(
                bodyPointSize: bodyPointSize.value,
                fontFamily: fontFamily.value,
                showsTimes: showsTimes.value,
                opensToolSteps: opensToolSteps.value,
                sendsWithCommandReturn: sendsWithCommandReturn.value
            )
        }
    }

    private nonisolated struct DeviceSnapshot: Sendable, Codable, Equatable {
        var bodyPointSize: Double
        var fontFamily: String
        var showsTimes: Bool
        var opensToolSteps: Bool
        var sendsWithCommandReturn: Bool

        init(from preferences: ConversationPreferences) {
            self.bodyPointSize = preferences.bodyPointSize
            self.fontFamily = preferences.fontFamily
            self.showsTimes = preferences.showsTimes
            self.opensToolSteps = preferences.opensToolSteps
            self.sendsWithCommandReturn = preferences.sendsWithCommandReturn
        }

        var preferences: ConversationPreferences {
            ConversationPreferences(
                bodyPointSize: bodyPointSize,
                fontFamily: fontFamily,
                showsTimes: showsTimes,
                opensToolSteps: opensToolSteps,
                sendsWithCommandReturn: sendsWithCommandReturn
            )
        }
    }

    private nonisolated struct Snapshot: Sendable, Codable, Equatable {
        var device: DeviceSnapshot
        var projectOverrides: [String: ProjectSettingsOverride]
        var app: AppPreferences?

        init(
            device: ConversationPreferences = ConversationPreferences(),
            projectOverrides: [UUID: ProjectSettingsOverride] = [:],
            app: AppPreferences = AppPreferences()
        ) {
            self.app = app
            self.device = DeviceSnapshot(from: device)
            self.projectOverrides = Dictionary(
                uniqueKeysWithValues: projectOverrides.map { ($0.key.uuidString, $0.value) }
            )
        }

        var typedOverrides: [UUID: ProjectSettingsOverride] {
            var mapped: [UUID: ProjectSettingsOverride] = [:]
            for (key, value) in projectOverrides {
                guard let uuid = UUID(uuidString: key), uuid == value.projectID, !value.isEmpty else {
                    continue
                }
                mapped[uuid] = value
            }
            return mapped
        }
    }

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private var devicePreferences = ConversationPreferences()
    private var projectOverrides: [UUID: ProjectSettingsOverride] = [:]
    private var app = AppPreferences()
    private var malformedLoadDetected = false

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "preferences.json")) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func didRecoverFromMalformedFile() -> Bool {
        malformedLoadDetected
    }

    /// Rewrites the current (or default) preferences atomically, clearing any malformed-file alert.
    func repair() throws {
        malformedLoadDetected = false
        try persist()
    }

    /// Loads persisted preferences from disk, falling back safely to defaults on missing or malformed JSON.
    @discardableResult
    func load() -> (device: ConversationPreferences, overrides: [UUID: ProjectSettingsOverride]) {
        guard let fileURL else {
            return (devicePreferences, projectOverrides)
        }

        guard let data = try? Data(contentsOf: fileURL) else {
            malformedLoadDetected = false
            return (devicePreferences, projectOverrides)
        }

        guard let snapshot = try? decoder.decode(Snapshot.self, from: data) else {
            malformedLoadDetected = true
            devicePreferences = ConversationPreferences()
            projectOverrides = [:]
            app = AppPreferences()
            return (devicePreferences, projectOverrides)
        }

        malformedLoadDetected = false
        devicePreferences = snapshot.device.preferences
        projectOverrides = snapshot.typedOverrides
        app = snapshot.app ?? AppPreferences()
        return (devicePreferences, projectOverrides)
    }

    /// Updates and atomically persists device-level preferences.
    func saveDevice(_ preferences: ConversationPreferences) throws {
        devicePreferences = preferences
        try persist()
    }

    func appPreferences() -> AppPreferences {
        app
    }

    /// Updates and atomically persists app-wide behavior preferences.
    func saveApp(_ preferences: AppPreferences) throws {
        app = preferences
        try persist()
    }

    /// Updates and atomically persists a project override. Empty overrides remove the entry.
    func saveOverride(_ override: ProjectSettingsOverride) throws {
        if override.isEmpty {
            projectOverrides.removeValue(forKey: override.projectID)
        } else {
            projectOverrides[override.projectID] = override
        }
        try persist()
    }

    /// Removes all overrides for the given project and persists atomically.
    func resetOverride(for projectID: UUID) throws {
        projectOverrides.removeValue(forKey: projectID)
        try persist()
    }

    /// Resolves effective preferences for a project, showing inherited device values and active overrides.
    func resolve(
        device: ConversationPreferences? = nil,
        projectID: UUID?
    ) -> ResolvedPreferences {
        let base = device ?? devicePreferences
        let override = projectID.flatMap { projectOverrides[$0] }

        return ResolvedPreferences(
            preferredProvider: Self.resolveValue(
                inherited: nil,
                override: override?.preferredProvider
            ),
            opensToolSteps: Self.resolveValue(
                inherited: base.opensToolSteps,
                override: override?.opensToolSteps
            ),
            showsTimes: Self.resolveValue(
                inherited: base.showsTimes,
                override: override?.showsTimes
            ),
            sendsWithCommandReturn: Self.resolveValue(
                inherited: base.sendsWithCommandReturn,
                override: override?.sendsWithCommandReturn
            ),
            bodyPointSize: ResolvedSetting(
                value: base.bodyPointSize,
                source: .device,
                inheritedValue: base.bodyPointSize,
                isOverridden: false
            ),
            fontFamily: ResolvedSetting(
                value: base.fontFamily,
                source: .device,
                inheritedValue: base.fontFamily,
                isOverridden: false
            )
        )
    }

    private func persist() throws {
        guard let fileURL else { return }

        try CoCoAppSupport.ensureParentDirectory(for: fileURL)
        let snapshot = Snapshot(
            device: devicePreferences,
            projectOverrides: projectOverrides,
            app: app
        )
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }

    private static func resolveValue<Value: Sendable & Hashable>(
        inherited: Value,
        override: Value?
    ) -> ResolvedSetting<Value> {
        if let override {
            return ResolvedSetting(
                value: override,
                source: .project,
                inheritedValue: inherited,
                isOverridden: true
            )
        }
        return ResolvedSetting(
            value: inherited,
            source: .device,
            inheritedValue: inherited,
            isOverridden: false
        )
    }
}
