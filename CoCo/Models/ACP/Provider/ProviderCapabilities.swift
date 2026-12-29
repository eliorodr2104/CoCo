import Foundation

/// Capabilities advertised by the agent during ACP `initialize`.
nonisolated struct ProviderCapabilities: Sendable, Hashable, Codable {

    var loadSession    : Bool
    var resumeSession  : Bool
    var forkSession    : Bool
    var imageInput     : Bool
    /// Takes the text of a file inside the prompt.
    var embeddedText   : Bool
    /// Takes a PDF inside the prompt. ACP has no way to say so, so there a PDF is always a link.
    var pdfInput       : Bool
    var supportsMCPHTTP: Bool
    var supportsMCPSSE : Bool
    /// Takes more words while it answers. Without it a steered message waits for the end of the turn.
    var steering       : Bool

    private enum CodingKeys: String, CodingKey {
        case loadSession
        case resumeSession
        case forkSession
        case imageInput
        case embeddedText
        case pdfInput
        case supportsMCPHTTP
        case supportsMCPSSE
        case steering
    }

    init(
        loadSession    : Bool = false,
        resumeSession  : Bool = false,
        forkSession    : Bool = false,
        imageInput     : Bool = false,
        embeddedText   : Bool = false,
        pdfInput       : Bool = false,
        supportsMCPHTTP: Bool = false,
        supportsMCPSSE : Bool = false,
        steering       : Bool = false
    ) {
        self.loadSession     = loadSession
        self.resumeSession   = resumeSession
        self.forkSession     = forkSession
        self.imageInput      = imageInput
        self.embeddedText    = embeddedText
        self.pdfInput        = pdfInput
        self.supportsMCPHTTP = supportsMCPHTTP
        self.supportsMCPSSE  = supportsMCPSSE
        self.steering        = steering
    }

    init(from decoder: any Decoder) throws {
        let container        = try decoder.container(keyedBy: CodingKeys.self)
        self.loadSession     = try container.decodeIfPresent(Bool.self, forKey: .loadSession) ?? false
        self.resumeSession   = try container.decodeIfPresent(Bool.self, forKey: .resumeSession) ?? false
        self.forkSession     = try container.decodeIfPresent(Bool.self, forKey: .forkSession) ?? false
        self.imageInput      = try container.decodeIfPresent(Bool.self, forKey: .imageInput) ?? false
        self.embeddedText    = try container.decodeIfPresent(Bool.self, forKey: .embeddedText) ?? false
        self.pdfInput        = try container.decodeIfPresent(Bool.self, forKey: .pdfInput) ?? false
        self.supportsMCPHTTP = try container.decodeIfPresent(Bool.self, forKey: .supportsMCPHTTP) ?? false
        self.supportsMCPSSE  = try container.decodeIfPresent(Bool.self, forKey: .supportsMCPSSE) ?? false
        self.steering        = try container.decodeIfPresent(Bool.self, forKey: .steering) ?? false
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
        self.embeddedText    = json?["promptCapabilities"]?["embeddedContext"]?.boolValue ?? false
        self.pdfInput        = false
        self.supportsMCPHTTP = json?["mcpCapabilities"]?["http"]?.boolValue ?? false
        self.supportsMCPSSE  = json?["mcpCapabilities"]?["sse"]?.boolValue ?? false
        self.steering        = false
    }

    private static func capabilityFlag(_ value: JSONValue?) -> Bool {
        switch value {
        case .bool(let enabled): enabled
        case .object:            true
        default:                 false
        }
    }
}
