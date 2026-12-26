#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// The one home for per-project settings and the opt-in local project finder (`COCO-008`).
struct ProjectsSettingsView: View {

    let services: AppServices

    @State
    private var selectedProjectID: UUID?

    @State
    private var isChoosingFolder = false

    /// Waits for the person to agree that its chats go too.
    @State
    private var projectToRemove: SidebarProject?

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
                Button("Add Project…", systemImage: "plus") { isChoosingFolder = true }
            } content: {
                if services.knownProjects.isEmpty {
                    Text("No projects yet. Add a folder, or find projects below.")
                        .font(.system(size: 13))
                        .foregroundStyle(SettingsInk.quiet)
                        .settingsBlock()
                } else {
                    projectList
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
        .fileImporter(
            isPresented            : $isChoosingFolder,
            allowedContentTypes    : [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let folders) = result, let folder = folders.first {
                add(folder)
            }
        }
        .confirmationDialog(
            "Remove “\(projectToRemove?.name ?? "")”?",
            isPresented: Binding(get: { projectToRemove != nil }, set: { if !$0 { projectToRemove = nil } }),
            presenting : projectToRemove
        ) { project in
            Button("Remove Project and Chats", role: .destructive) {
                services.removeProject(project.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { project in
            Text(Self.removalWarning(chats: project.threads.count))
        }
    }

    /// One block of the card, so that the lines are as wide as the chosen row between them.
    private var projectList: some View {
        VStack(spacing: 0) {
            ForEach(services.knownProjects) { project in
                if project.id != services.knownProjects.first?.id {
                    Rectangle()
                        .fill(Color.primary.opacity(SettingsInk.hairline))
                        .frame(height: 1)
                }
                ProjectSettingsRow(
                    project     : project,
                    remote      : project.folderURL.flatMap { remotes[$0] },
                    hasOverrides: services.projectOverrides[project.id] != nil,
                    isSelected  : project.id == selectedProject?.id,
                    onSelect    : { selectedProjectID = project.id },
                    onRemove    : services.onRemoveProject == nil ? nil : { remove(project) }
                )
            }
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
                Text("No new projects found. If one is missing, use Add Project. macOS may ask before CoCo can read some folders.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .settingsBlock()
            }
        }
    }

    static func removalWarning(chats: Int) -> String {
        let deleted = chats == 1 ? "Its chat is deleted" : "Its \(chats) chats are deleted"
        return "\(deleted) from CoCo and can’t be recovered. If an agent is still working, it is stopped. The folder on disk is not touched."
    }

    /// A folder that is a project already is only selected.
    private func add(_ folder: URL) {
        services.addProject(folderURL: folder)
        let path = folder.standardizedFileURL.path
        selectedProjectID = services.knownProjects.first { $0.folderURL?.standardizedFileURL.path == path }?.id
    }

    /// Asks first when there are chats to lose.
    private func remove(_ project: SidebarProject) {
        if project.threads.isEmpty {
            services.removeProject(project.id)
        } else {
            projectToRemove = project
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
