#if os(macOS)
import Foundation

extension AppServices {

    /// The value in use, what is under it, and whose it is.
    func resolved(
        _ preference: OverridablePreference,
        in projectID: UUID?
    ) -> ResolvedSetting<Bool> {
        let inherited = devicePreferences[keyPath: preference.device]
        let own       = projectID.flatMap { projectOverrides[$0] }?[keyPath: preference.override]
        return ResolvedSetting(
            value         : own ?? inherited,
            source        : own == nil ? .device : .project,
            inheritedValue: inherited,
            isOverridden  : own != nil
        )
    }

    /// Changes it for a project alone, or for this Mac and so for every project that has none of its own.
    func set(
        _ value         : Bool,
        for preference  : OverridablePreference,
        in projectID    : UUID?
    ) {
        if let projectID {
            changeOverride(of: projectID) { $0[keyPath: preference.override] = value }
        } else {
            var updated = devicePreferences
            updated[keyPath: preference.device] = value
            saveDevicePreferences(updated)
        }
    }

    /// Takes the project's own value away. The inherited one is not copied in its place, so it goes on following it.
    func reset(
        _ preference: OverridablePreference,
        in projectID: UUID
    ) {
        changeOverride(of: projectID) { $0[keyPath: preference.override] = nil }
    }

    func changeOverride(
        of projectID: UUID,
        _ change    : (inout ProjectSettingsOverride) -> Void
    ) {
        var override = projectOverrides[projectID] ?? ProjectSettingsOverride(projectID: projectID)
        change(&override)
        saveProjectOverride(override)
    }

    /// The projects a change of this Mac's value does not reach.
    func projects(overriding preference: OverridablePreference) -> [SidebarProject] {
        knownProjects.filter { projectOverrides[$0.id]?[keyPath: preference.override] != nil }
    }
}
#endif
