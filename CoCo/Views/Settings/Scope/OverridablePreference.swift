#if os(macOS)
/// Something this Mac has a value for and a project can have its own.
struct OverridablePreference {

    let device  : WritableKeyPath<ConversationPreferences, Bool>
    let override: WritableKeyPath<ProjectSettingsOverride, Bool?>

    static let sendsWithCommandReturn = Self(device: \.sendsWithCommandReturn, override: \.sendsWithCommandReturn)
    static let showsTimes             = Self(device: \.showsTimes, override: \.showsTimes)
    static let opensToolSteps         = Self(device: \.opensToolSteps, override: \.opensToolSteps)
}
#endif
