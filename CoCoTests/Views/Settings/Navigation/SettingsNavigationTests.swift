import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Settings navigation")
struct SettingsNavigationTests {

    @Test("A stored pane comes back, and one that is not a pane is the first")
    func stored() {
        for tab in SettingsTab.allCases {
            #expect(SettingsTab(stored: tab.rawValue) == tab)
        }
        #expect(SettingsTab(stored: "") == .general)
        #expect(SettingsTab(stored: "telemetry") == .general)
        // What the Editor's pane had is in Appearance now.
        #expect(SettingsTab(stored: "editor") == .appearance)
        // Written by earlier versions: they must not change.
        #expect(SettingsTab.allCases.map(\.rawValue) == [
            "general", "appearance", "shortcuts", "voice", "projects", "git", "providers", "mcpTools", "browser", "permissions", "about",
        ])
    }

    @Test("What is found opens its pane and is arrived at again each time")
    func open() {
        let navigation = SettingsNavigation()
        navigation.open(.proxyKey)
        #expect(navigation.tab == .providers)
        let first = navigation.arrival
        #expect(first?.item == .proxyKey)
        navigation.open(.proxyKey)
        #expect(navigation.arrival != first)
        navigation.select(.about)
        #expect(navigation.tab == .about)
        #expect(navigation.arrival == nil)
    }

    @Test("Return opens the first thing found, and nothing when nothing is")
    func openFirst() {
        let navigation = SettingsNavigation()
        navigation.openFirst()
        #expect(navigation.tab == .general && navigation.arrival == nil)
        navigation.query = "zebra"
        navigation.openFirst()
        #expect(navigation.tab == .general && navigation.arrival == nil)
        navigation.query = "code font"
        navigation.openFirst()
        #expect(navigation.tab == .appearance && navigation.arrival?.item == .codeFont)
    }

    @Test("A project that is gone is this Mac again")
    func project() {
        let projects = ["One", "Two"].map { SidebarProject(name: $0, folderURL: nil) }
        let navigation = SettingsNavigation()
        #expect(navigation.project(in: projects) == nil)
        navigation.projectID = projects[1].id
        #expect(navigation.project(in: projects)?.id == projects[1].id)
        #expect(navigation.project(in: [projects[0]]) == nil)
    }
}
