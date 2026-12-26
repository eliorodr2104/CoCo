import Foundation
import Testing
@testable import CoCo

/// Everything here is in memory.
@MainActor
@Suite("Settings scope")
struct SettingsScopeTests {

    private static let preferences: [OverridablePreference] = [.sendsWithCommandReturn, .showsTimes, .opensToolSteps]

    @Test("A project follows this Mac until it has a value of its own, and again once that is reset")
    func resetFollows() async {
        let services = await services()
        let (one, two) = (services.knownProjects[0].id, services.knownProjects[1].id)

        for preference in Self.preferences {
            let device = services.resolved(preference, in: nil).value
            #expect(!services.resolved(preference, in: one).isOverridden)

            services.set(!device, for: preference, in: one)
            let own = services.resolved(preference, in: one)
            #expect(own.value == !device && own.isOverridden && own.inheritedValue == device && own.source == .project)
            #expect(services.resolved(preference, in: nil).value == device)
            #expect(services.resolved(preference, in: two).value == device)
            #expect(services.projects(overriding: preference).map(\.id) == [one])

            services.reset(preference, in: one)
            #expect(!services.resolved(preference, in: one).isOverridden)
            // No copy of the value was left behind: a later change of this Mac's reaches it.
            services.set(!device, for: preference, in: nil)
            #expect(services.resolved(preference, in: one).value == !device)
            #expect(services.resolved(preference, in: one).source == .device)
        }
        #expect(services.projectOverrides[one] == nil)
    }

    @Test("An override equal to this Mac's value is still the project's own")
    func equalValue() async {
        let services = await services()
        let project = services.knownProjects[0].id
        let device = services.resolved(.showsTimes, in: nil).value
        services.set(device, for: .showsTimes, in: project)
        services.set(!device, for: .showsTimes, in: nil)
        #expect(services.resolved(.showsTimes, in: project).value == device)
    }

    @Test("Resetting one leaves the project's others")
    func resetOne() async {
        let services = await services()
        let project = services.knownProjects[0].id
        services.changeOverride(of: project) { $0.preferredProvider = .codex }
        services.set(true, for: .opensToolSteps, in: project)
        services.reset(.opensToolSteps, in: project)
        #expect(services.projectOverrides[project]?.preferredProvider == .codex)
        #expect(services.projectOverrides[project]?.opensToolSteps == nil)
    }

    @Test("VoiceOver still says whose value it is, though no row shows it")
    func spokenScope() {
        #expect(SettingsScopeNote.words(for: nil, isOverridden: false, inherited: "Off").isEmpty)
        #expect(SettingsScopeNote.words(for: "One", isOverridden: false, inherited: "Off") == "Follows this Mac.")
        #expect(SettingsScopeNote.words(for: "One", isOverridden: true, inherited: "Off") == "Set for One. This Mac: Off.")
    }

    private func services() async -> AppServices {
        let services = AppServices.makePreviewServices()
        await services.restoration?.value
        services.knownProjects = ["One", "Two"].map { SidebarProject(name: $0, folderURL: nil) }
        services.projectOverrides = [:]
        return services
    }
}
