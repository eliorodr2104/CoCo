#if os(macOS)
import AppIntents

struct ToggleDetailsIntent: AppIntent {

    static let title         : LocalizedStringResource = "Toggle Details in CoCo"
    static let description   = IntentDescription("Shows or hides the Details pane.")
    static let supportedModes: IntentModes             = .foreground(.immediate)

    @Dependency
    private var router: AppIntentRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        try await router.toggleDetails()
        return .result()
    }
}
#endif
