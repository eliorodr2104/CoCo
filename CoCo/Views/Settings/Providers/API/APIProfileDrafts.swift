#if os(macOS)
/// What is typed and not saved, for each server apart: going to another one and back loses nothing, and nothing typed
/// for one is ever shown or saved for another.
nonisolated struct APIProfileDrafts: Sendable, Equatable {

    /// The server that is shown, as it was last saved.
    struct Shown: Sendable, Equatable {

        let kind         : APIProfileKind
        let configuration: CLIProxyConfiguration
    }

    private var addresses: [APIProfileKind: APIProfileDraft] = [:]
    private var keys     : [APIProfileKind: APIProfileKeyEntry] = [:]
    /// Only CLIProxyAPI has one.
    var managementKey = APIProfileKeyEntry()

    /// Read from what is saved until something else is typed, so it is right from the first moment a server is shown.
    subscript(shown: Shown) -> APIProfileDraft {
        get { addresses[shown.kind] ?? APIProfileDraft(of: shown.kind, configuration: shown.configuration) }
        set {
            let saved = APIProfileDraft(of: shown.kind, configuration: shown.configuration)
            addresses[shown.kind] = newValue == saved ? nil : newValue
        }
    }

    subscript(key kind: APIProfileKind) -> APIProfileKeyEntry {
        get { keys[kind] ?? APIProfileKeyEntry() }
        set { keys[kind] = newValue == APIProfileKeyEntry() ? nil : newValue }
    }

    /// Lets go of what a change of a server's settings has settled. Showing another server settles nothing.
    mutating func settle(from old: Shown, to new: Shown) {
        guard old.kind == new.kind else { return }

        let hasMoved = old.configuration.baseURLString != new.configuration.baseURLString
        if hasMoved { addresses[new.kind] = nil }
        // A key is typed for one server only.
        if hasMoved || old.configuration.keyOrigin != new.configuration.keyOrigin { keys[new.kind] = nil }
        if new.kind == .cliProxy, hasMoved || old.configuration.managementKeyOrigin != new.configuration.managementKeyOrigin {
            managementKey = APIProfileKeyEntry()
        }
    }
}
#endif
