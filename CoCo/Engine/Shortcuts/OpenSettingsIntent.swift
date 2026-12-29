#if os(macOS)
import AppIntents

struct OpenSettingsIntent: AppIntent {

    static let title         : LocalizedStringResource = "Open CoCo Settings"
    static let description   = IntentDescription("Opens CoCo's Settings window.")
    static let supportedModes: IntentModes             = .foreground(.immediate)

    static var parameterSummary: some ParameterSummary {
        Summary("Open CoCo Settings") {
            \.$section
        }
    }

    @Parameter(title: "Section")
    var section: SettingsTab?

    @Dependency
    private var router: AppIntentRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        await router.openSettings(section)
        return .result()
    }
}
#endif
