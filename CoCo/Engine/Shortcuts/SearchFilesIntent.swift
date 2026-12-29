#if os(macOS)
import AppIntents

struct SearchFilesIntent: AppIntent {

    static let title         : LocalizedStringResource = "Search Files in CoCo"
    static let description   = IntentDescription("Shows the project's files, ready to search them.")
    static let supportedModes: IntentModes             = .foreground(.immediate)

    @Dependency
    private var router: AppIntentRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        try await router.searchFiles()
        return .result()
    }
}
#endif
