import Foundation

/// Line-delimited JSON transport seam connecting `ACPClient` to an agent process or test double.
nonisolated protocol ACPTransport: Sendable {

    var incomingLines: AsyncStream<Data> { get }

    func start() async throws(ProviderError)
    func sendLine(_ data: Data) async throws(ProviderError)
    func stop() async
    func recentDiagnostics() async -> String
}
