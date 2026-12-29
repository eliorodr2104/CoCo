import Foundation

/// One selectable answer offered by an agent in `session/request_permission`.
nonisolated struct ProviderPermissionOption: Sendable, Hashable, Identifiable {

    enum Kind: String, Sendable, Hashable {
        case allowOnce    = "allow_once"
        case allowAlways  = "allow_always"
        case rejectOnce   = "reject_once"
        case rejectAlways = "reject_always"
    }

    let optionID: String
    let name    : String
    let kind    : Kind?

    var id: String { optionID }

    var allows: Bool { kind == .allowOnce || kind == .allowAlways }

    init(
        optionID: String,
        name    : String,
        kind    : Kind? = nil
    ) {
        self.optionID = optionID
        self.name     = name
        self.kind     = kind
    }

    init?(json: JSONValue) {
        guard let optionID = json["optionId"]?.stringValue,
              let name = json["name"]?.stringValue else {
            return nil
        }
        let kind = json["kind"]?.stringValue.flatMap(Kind.init(rawValue:))
        self.init(
            optionID: optionID,
            name    : name,
            kind    : kind
        )
    }
}

nonisolated extension [ProviderPermissionOption] {

    /// The option that says `decision` and commits to the least. "Allow always" is never it: only the person
    /// may pick that.
    func narrowest(for decision: ProviderPermissionRule.Decision) -> ProviderPermissionOption? {
        switch decision {
        case .allow: first { $0.kind == .allowOnce }
        case .deny:  first { $0.kind == .rejectOnce } ?? first { $0.kind == .rejectAlways }
        }
    }
}
