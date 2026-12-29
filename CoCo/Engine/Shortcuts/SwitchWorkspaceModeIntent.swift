#if os(macOS)
import AppIntents

struct SwitchWorkspaceModeIntent: AppIntent {

    static let title         : LocalizedStringResource = "Switch CoCo Workspace Mode"
    static let description   = IntentDescription("Shows the chat or the project's files.")
    static let supportedModes: IntentModes             = .foreground(.immediate)

    static var parameterSummary: some ParameterSummary {
        Summary("Switch CoCo to \(\.$mode)")
    }

    @Parameter(title: "Mode")
    var mode: WorkspaceMode

    @Dependency
    private var router: AppIntentRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        try await router.show(mode)
        return .result()
    }
}
#endif
