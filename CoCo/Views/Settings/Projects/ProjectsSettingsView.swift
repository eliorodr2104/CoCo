#if os(macOS)
import SwiftUI

/// The one home for per-project settings and the opt-in local project finder (`COCO-008`).
struct ProjectsSettingsView: View {

    let services: AppServices

    @State
    private var selectedProjectID: UUID?

    @State
    private var remotes: [URL: String] = [:]

    @State
    private var discovered: [DiscoveredProject] = []

    @State
    private var isFinding = false

    @State
    private var didSearch = false

    private var selectedProject: SidebarProject? {
        services.knownProjects.first { $0.id == selectedProjectID } ?? services.knownProjects.first
    }

    private var newDiscoveries: [DiscoveredProject] {
        let known = Set(services.knownProjects.compactMap { $0.folderURL?.standardizedFileURL.path })
        return discovered.filter { !known.contains($0.url.standardizedFileURL.path) }
    }

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : "Projects",
                footer: "Projects and their overrides are saved on this Mac.",
                item  : .knownProjects
            ) {
                if services.knownProjects.isEmpty {
                    Text("No projects yet. Choose a folder in the composer, or find projects below.")
                        .font(.system(size: 13))
                        .foregroundStyle(SettingsInk.quiet)
                        .settingsBlock()
                } else {
                    ForEach(services.knownProjects) { project in
                        ProjectSettingsRow(
                            project     : project,
                            remote      : project.folderURL.flatMap { remotes[$0] },
                            hasOverrides: services.projectOverrides[project.id] != nil,
                            isSelected  : project.id == selectedProject?.id
                        ) {
                            selectedProjectID = project.id
                        }
                    }
                }
            }

            if let project = selectedProject {
                ProjectOverridesSection(services: services, project: project)
                    .environment(\.settingsProject, project)
            }

            discoverySection
        }
        .task(id: services.knownProjects.compactMap(\.folderURL)) {
            await loadRemotes()
        }
    }

    private var discoverySection: some View {
        SettingsSection(
            title : "Discover",
            footer: "Looks only when you click. Reads metadata, never credentials."
        ) {
            SettingsRow(.findProjects) {
                HStack(spacing: 10) {
                    if isFinding {
                        SettingsProgress(text: "Looking…")
                    }
                    Button("Find Projects") {
                        Task { await findProjects() }
                    }
                    .disabled(isFinding)
                }
            }

            ForEach(newDiscoveries) { found in
                SettingsRow(
                    found.name,
                    detail: [found.source.badgeTitle, found.gitRemote, found.url.path(percentEncoded: false)]
                        .compactMap(\.self)
                        .joined(separator: " · ")
                ) {
                    Button("Add") {
                        services.addProject(folderURL: found.url)
                    }
                    .accessibilityLabel("Add \(found.name)")
                }
            }

            if didSearch, !isFinding, newDiscoveries.isEmpty {
                Text("No new projects found. If one is missing, use Choose Folder in the composer. macOS may ask before CoCo can read some folders.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .settingsBlock()
            }
        }
    }

    private func loadRemotes() async {
        let folders = services.knownProjects.compactMap(\.folderURL)
        remotes = await Task.detached {
            var found: [URL: String] = [:]
            for folder in folders {
                found[folder] = LocalSessionImportService.readSanitizedGitRemote(for: folder)
            }
            return found
        }.value
    }

    private func findProjects() async {
        isFinding = true
        defer { isFinding = false }

        discovered = await Task.detached(priority: .userInitiated) {
            LocalSessionImportService.discover()
        }.value
        didSearch = true
    }
}

#Preview("Projects Settings · Dark") {
    ProjectsSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.dark)
}
#endif
