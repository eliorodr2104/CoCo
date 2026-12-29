import Foundation

/// Privacy-safe diagnostic entry capturing ACP/CLI connection metadata without storing prompt
/// bodies, argv, headers, environment values, file paths, or raw stderr output.
nonisolated struct ProviderDiagnosticEvent: Sendable, Hashable, Identifiable {

    enum Phase: String, Sendable, Hashable {
        case discovery
        case launch
        case initialize
        case session
        case request
        case transport
        case permission
    }

    enum Direction: String, Sendable, Hashable {
        case outgoing
        case incoming
        case local
    }

    let id             : UUID
    let timestamp      : Date
    let provider       : ModelProvider
    let phase          : Phase
    let direction      : Direction
    let kind           : String
    let correlationID  : String?
    let durationMs     : Double?
    let outcome        : String
    let withheldContent: Bool

    init(
        id             : UUID = UUID(),
        timestamp      : Date = Date(),
        provider       : ModelProvider,
        phase          : Phase,
        direction      : Direction,
        kind           : String,
        correlationID  : String? = nil,
        durationMs     : Double? = nil,
        outcome        : String,
        withheldContent: Bool = false
    ) {
        self.id              = id
        self.timestamp       = timestamp
        self.provider        = provider
        self.phase           = phase
        self.direction       = direction
        self.kind            = kind
        self.correlationID   = correlationID
        self.durationMs      = durationMs
        self.outcome         = outcome
        self.withheldContent = withheldContent
    }
}
