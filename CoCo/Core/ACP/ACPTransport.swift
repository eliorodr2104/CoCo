import Foundation

/// Line-delimited JSON transport seam connecting `ACPClient` to an agent process or test double.
nonisolated protocol ACPTransport: Sendable {

    var incomingLines: AsyncStream<Data> { get }

    func start() async throws(ACPError)
    func sendLine(_ data: Data) async throws(ACPError)
    func stop() async
    func recentDiagnostics() async -> String
}
