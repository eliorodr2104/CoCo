import Foundation

/// Live model and reasoning options advertised and acknowledged for an ACP session.
nonisolated struct ProviderSessionOptions: Sendable, Hashable, Codable {

    /// Fallback used when an agent does not advertise or report dynamic session options.
    static let providerDefault = ProviderSessionOptions()

    let modelID                 : String?
    let reasoningEffort         : ReasoningEffort?
    let availableModels         : [ModelInfo]
    let advertisesDynamicOptions: Bool
    /// Nil when the agent has none to choose from.
    var permissionModes         : PermissionModes?

    init(
        modelID                 : String? = nil,
        reasoningEffort         : ReasoningEffort? = nil,
        availableModels         : [ModelInfo] = [],
        advertisesDynamicOptions: Bool = false,
        permissionModes         : PermissionModes? = nil
    ) {
        self.modelID                  = modelID
        self.reasoningEffort          = reasoningEffort
        self.availableModels          = availableModels
        self.advertisesDynamicOptions = advertisesDynamicOptions
        self.permissionModes          = permissionModes
    }
}
