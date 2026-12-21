import Foundation

/// Effective value of a setting along with its inherited default and active scope (`COCO-008`).
nonisolated struct ResolvedSetting<Value: Sendable & Hashable>: Sendable, Hashable {

    let value: Value
    let source: SettingsScope
    let inheritedValue: Value
    let isOverridden: Bool

    init(
        value: Value,
        source: SettingsScope,
        inheritedValue: Value,
        isOverridden: Bool
    ) {
        self.value = value
        self.source = source
        self.inheritedValue = inheritedValue
        self.isOverridden = isOverridden
    }
}
