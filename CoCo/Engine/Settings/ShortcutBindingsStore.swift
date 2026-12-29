import Foundation

/// Persists customized shortcuts atomically to `shortcuts.json`. Only changes from the defaults
/// are written, so new defaults reach people who never customized an action.
actor ShortcutBindingsStore {

    static let defaults: [ShortcutAction: ShortcutBinding] = Dictionary(
        uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.defaultBinding) }
    )

    private var file     : PreservedJSONFile
    private var overrides: [ShortcutAction: ShortcutBinding] = [:]

    private(set) var didRecoverFromMalformedFile = false

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "shortcuts.json")) {
        self.file = PreservedJSONFile(url: fileURL)
    }

    /// Effective bindings: defaults with persisted overrides. Invalid or clashing entries are skipped.
    @discardableResult
    func load() -> [ShortcutAction: ShortcutBinding] {
        overrides = [:]
        let stored = file.read([String: ShortcutBinding].self)
        didRecoverFromMalformedFile = file.backupURL != nil || file.isBlocked
        guard let stored else { return bindings() }

        for action in ShortcutAction.allCases {
            guard let binding = stored[action.rawValue],
                  (try? validate(binding, for: action)) != nil else { continue }
            overrides[action] = binding
        }
        return bindings()
    }

    func bindings() -> [ShortcutAction: ShortcutBinding] {
        Self.defaults.merging(overrides) { _, custom in custom }
    }

    @discardableResult
    func set(
        _ binding : ShortcutBinding,
        for action: ShortcutAction
    ) throws(ShortcutBindingError) -> [ShortcutAction: ShortcutBinding] {
        try validate(binding, for: action)
        var updated = overrides
        updated[action] = binding == action.defaultBinding ? nil : binding
        try persist(updated)
        return bindings()
    }

    /// Restores one default, refusing when another action has since taken that combination.
    @discardableResult
    func reset(_ action: ShortcutAction) throws(ShortcutBindingError) -> [ShortcutAction: ShortcutBinding] {
        guard overrides[action] != nil else { return bindings() }
        return try set(action.defaultBinding, for: action)
    }

    @discardableResult
    func resetAll() throws(ShortcutBindingError) -> [ShortcutAction: ShortcutBinding] {
        try persist([:])
        return bindings()
    }

    private func validate(
        _ binding : ShortcutBinding,
        for action: ShortcutAction
    ) throws(ShortcutBindingError) {
        guard action.isRecordable else { throw .notRecordable }
        guard binding.isValidKey,
              binding.modifiers.contains(.command) || binding.modifiers.contains(.control) else {
            throw .missingModifier
        }
        // Saving and closing have reserved combinations for their defaults, which only they may take.
        guard binding == action.defaultBinding || !ShortcutBinding.reserved.contains(binding) else { throw .reserved }
        if let other = bindings().first(where: { $0.key != action && $0.value == binding && !action.shares(with: $0.key) })?.key {
            throw .conflict(other)
        }
    }

    private func persist(_ updated: [ShortcutAction: ShortcutBinding]) throws(ShortcutBindingError) {
        do {
            try file.write(Dictionary(uniqueKeysWithValues: updated.map { ($0.key.rawValue, $0.value) }))
        } catch {
            throw .saveFailed
        }
        overrides = updated
    }
}
