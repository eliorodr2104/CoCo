#if os(macOS)
import Foundation

/// What the menus do with all of the tabs.
extension EditorSession {

    /// Closes every tab as `close` does, up to the first the person has to be asked about.
    func closeAll() async {
        for tab in tabs {
            await close(tab.id)
            if leaving != nil { return }
        }
    }

    /// Shows the tab some steps away, from the last around to the first.
    func choose(offset: Int) {
        guard let index = tabs.firstIndex(where: { $0.id == activeID }) else { return }

        choose(tabs[((index + offset) % tabs.count + tabs.count) % tabs.count].id)
    }
}
#endif
