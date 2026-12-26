#if os(macOS)
import Foundation
import Testing
@testable import CoCo

/// Everything here is in memory.
@MainActor
@Suite("Projects removed and added from Settings")
struct ProjectRemovalTests {

    @Test("A removed project goes from every list, with its overrides, and the others stay")
    func removes() async throws {
        let services = await services()
        let (one, two) = (services.knownProjects[0], services.knownProjects[1])
        services.projectsAwaitingSidebar = [one, two]
        services.set(true, for: .opensToolSteps, in: one.id)
        services.set(true, for: .opensToolSteps, in: two.id)
        var removed: [UUID] = []
        services.onRemoveProject = { removed.append($0) }

        services.removeProject(one.id)
        #expect(removed == [one.id])
        #expect(services.knownProjects == [two])
        #expect(services.projectsAwaitingSidebar == [two])
        #expect(services.projectOverrides[one.id] == nil)
        #expect(services.projectOverrides[two.id]?.opensToolSteps == true)
        await services.finishWrites()
        #expect(await services.preferencesStore.load().overrides.keys.sorted { $0.uuidString < $1.uuidString } == [two.id])
    }

    @Test("Nothing is removed while nobody can take it out of the sidebar")
    func needsTheShell() async {
        let services = await services()
        let before   = services.knownProjects
        services.set(true, for: .opensToolSteps, in: before[0].id)
        services.removeProject(before[0].id)
        #expect(services.knownProjects == before)
        #expect(services.projectOverrides[before[0].id] != nil)
    }

    @Test("A project added from Settings waits for the sidebar under the same ID, and is added once")
    func adds() async throws {
        let services = await services()
        let folder   = URL(filePath: "/tmp/coco-added", directoryHint: .isDirectory)
        services.addProject(folderURL: folder)
        services.addProject(folderURL: folder)
        let added = try #require(services.knownProjects.last)
        #expect(services.knownProjects.count == 3)
        #expect(services.projectsAwaitingSidebar == [added])

        let sidebar = SidebarViewModel()
        sidebar.adopt(added)
        #expect(sidebar.projects.map(\.id) == [added.id])
    }

    @Test("The warning counts the chats that go", arguments: [(1, "Its chat is deleted"), (3, "Its 3 chats are deleted")])
    func warns(chats: Int, start: String) {
        let words = ProjectsSettingsView.removalWarning(chats: chats)
        #expect(words.hasPrefix(start))
        #expect(words.contains("The folder on disk is not touched."))
    }

    private func services() async -> AppServices {
        let services = AppServices.makePreviewServices()
        await services.restoration?.value
        services.knownProjects    = ["One", "Two"].map { SidebarProject(name: $0, folderURL: URL(filePath: "/tmp/\($0)")) }
        services.projectOverrides = [:]
        return services
    }
}
#endif
