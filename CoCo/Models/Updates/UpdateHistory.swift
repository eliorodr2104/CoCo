import Foundation

/// Which versions have run here, for the first launch of a new one to tell what changed. A file of its own, that earlier
/// versions neither read nor lose.
nonisolated struct UpdateHistory: Equatable, Sendable, Codable {

    var lastSeenVersion       : String?
    /// Its news were not read to the end: an app that quits meanwhile shows them again.
    var pendingWhatsNewVersion: String?

    /// Notes that `version` runs. `isNewInstall` is for somebody who has never used the app: to them all of it is new.
    mutating func noteLaunch(
        of version  : String,
        isNewInstall: Bool,
        hasNews     : (String) -> Bool
    ) {
        defer { lastSeenVersion = version }

        if version == lastSeenVersion {
            if pendingWhatsNewVersion != version { pendingWhatsNewVersion = nil }
            return
        }
        // Versions before 0.0.3 kept no history, so whoever has used one of them has none.
        let isUpdate = lastSeenVersion.map { $0.compare(version, options: .numeric) == .orderedAscending } ?? !isNewInstall
        pendingWhatsNewVersion = isUpdate && hasNews(version) ? version : nil
    }
}
