#if os(macOS)
import Foundation
import Observation

/// Where the Settings window is: the open pane, what is looked for, and whose settings are shown.
@Observable
@MainActor
final class SettingsNavigation {

    private(set) var tab = SettingsTab.general

    /// What the search last led to, for its pane to show.
    private(set) var arrival: SettingsArrival?

    var query = ""

    /// The project whose values are shown and changed; nil for this Mac's.
    var projectID: UUID?

    var search: SettingsSearch { SettingsSearch(query) }

    func select(_ tab: SettingsTab) {
        self.tab = tab
        arrival  = nil
    }

    func open(_ item: SettingsItem) {
        tab     = item.tab
        arrival = SettingsArrival(item: item, count: (arrival?.count ?? 0) + 1)
    }

    /// The best there is for what was typed.
    func openFirst() {
        guard search.isActive, let match = search.matches.first else { return }

        if let item = match.items.first {
            open(item)
        } else {
            select(match.tab)
        }
    }

    /// The chosen project while there is one. Gone from the sidebar, it is this Mac again and never another project.
    func project(in projects: [SidebarProject]) -> SidebarProject? {
        projects.first { $0.id == projectID }
    }
}
#endif
