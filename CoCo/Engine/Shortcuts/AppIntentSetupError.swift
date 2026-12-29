#if os(macOS)
import AppIntents

/// What Shortcuts says of an action that needs the workspace while onboarding has its place.
nonisolated struct AppIntentSetupError: Error, CustomLocalizedStringResourceConvertible {

    var localizedStringResource: LocalizedStringResource { "Finish setting up CoCo first." }
}
#endif
