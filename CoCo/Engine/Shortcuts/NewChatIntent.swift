#if os(macOS)
import AppIntents

struct NewChatIntent: AppIntent {

    static let title         : LocalizedStringResource = "New Chat in CoCo"
    static let description   = IntentDescription("Opens a new chat.")
    static let supportedModes: IntentModes             = .foreground(.immediate)

    @Dependency
    private var router: AppIntentRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        try await router.newChat()
        return .result()
    }
}
#endif
