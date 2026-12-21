import Foundation

/// Capabilities advertised by the agent during ACP `initialize`.
nonisolated struct ACPAgentCapabilities: Sendable, Hashable, Codable {

    var loadSession    : Bool
    var resumeSession  : Bool
    var forkSession    : Bool
    var imageInput     : Bool
    var supportsMCPHTTP: Bool
    var supportsMCPSSE : Bool

    private enum CodingKeys: String, CodingKey {
        case loadSession
        case resumeSession
        case forkSession
        case imageInput
        case supportsMCPHTTP
        case supportsMCPSSE
    }

    init(
        loadSession    : Bool = false,
        resumeSession  : Bool = false,
        forkSession    : Bool = false,
        imageInput     : Bool = false,
        supportsMCPHTTP: Bool = false,
        supportsMCPSSE : Bool = false
    ) {
        self.loadSession     = loadSession
        self.resumeSession   = resumeSession
        self.forkSession     = forkSession
        self.imageInput      = imageInput
        self.supportsMCPHTTP = supportsMCPHTTP
        self.supportsMCPSSE  = supportsMCPSSE
    }

    init(from decoder: any Decoder) throws {
        let container        = try decoder.container(keyedBy: CodingKeys.self)
        self.loadSession     = try container.decodeIfPresent(Bool.self, forKey: .loadSession) ?? false
        self.resumeSession   = try container.decodeIfPresent(Bool.self, forKey: .resumeSession) ?? false
        self.forkSession     = try container.decodeIfPresent(Bool.self, forKey: .forkSession) ?? false
        self.imageInput      = try container.decodeIfPresent(Bool.self, forKey: .imageInput) ?? false
        self.supportsMCPHTTP = try container.decodeIfPresent(Bool.self, forKey: .supportsMCPHTTP) ?? false
        self.supportsMCPSSE  = try container.decodeIfPresent(Bool.self, forKey: .supportsMCPSSE) ?? false
    }

    init(json: JSONValue?) {
        self.loadSession     = json?["loadSession"]?.boolValue ?? false
        self.resumeSession   = json?["resumeSession"]?.boolValue
            ?? Self.capabilityFlag(json?["sessionCapabilities"]?["resume"])
        self.forkSession     = json?["forkSession"]?.boolValue
            ?? Self.capabilityFlag(json?["sessionCapabilities"]?["fork"])
        self.imageInput      = json?["imageInput"]?.boolValue
            ?? json?["promptCapabilities"]?["image"]?.boolValue
            ?? false
        self.supportsMCPHTTP = json?["mcpCapabilities"]?["http"]?.boolValue ?? false
        self.supportsMCPSSE  = json?["mcpCapabilities"]?["sse"]?.boolValue ?? false
    }

    private static func capabilityFlag(_ value: JSONValue?) -> Bool {
        switch value {
        case .bool(let enabled): enabled
        case .object:            true
        default:                 false
        }
    }
}
