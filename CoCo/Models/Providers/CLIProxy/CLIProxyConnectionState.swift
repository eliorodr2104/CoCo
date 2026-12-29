/// What is known of the CLIProxyAPI server. Nothing is asked of it until the person tests the connection.
nonisolated enum CLIProxyConnectionState: Sendable, Equatable {
    case unconfigured
    case disabled
    case notTested
    case checking
    case connected(models: [CLIProxyModel])
    case failed(message: String)
}
