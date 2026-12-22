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
        Form {
            Section {
                if services.knownProjects.isEmpty {
                    Text("No projects yet. Choose a folder in the composer, or find projects below.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(services.knownProjects) { project in
                        projectRow(project)
                    }
                }
            } header: {
                Text("Projects")
            } footer: {
                Text("CoCo does not save its project list yet, so overrides last until you quit (COCO-012).")
            }

            if let project = selectedProject {
                overridesSection(for: project)
            }

            discoverySection
        }
        .formStyle(.grouped)
        .task(id: services.knownProjects.compactMap(\.folderURL)) {
            await loadRemotes()
        }
    }

    private func projectRow(_ project: SidebarProject) -> some View {
        let isSelected = project.id == selectedProject?.id
        return Button {
            selectedProjectID = project.id
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "folder.fill" : "folder")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name)
                        .font(.callout.weight(.medium))
                    Text(project.folderURL?.path(percentEncoded: false) ?? "No folder linked")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let folder = project.folderURL, let remote = remotes[folder] {
                        Label(remote, systemImage: "arrow.triangle.branch")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if services.projectOverrides[project.id] != nil {
                    StatusPill(title: "Overrides", color: Color(services.activeTheme.accentColorName))
                }
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func overridesSection(for project: SidebarProject) -> some View {
        let override = services.projectOverrides[project.id] ?? ProjectSettingsOverride(projectID: project.id)

        return Section {
            overrideRow(
                title         : "Preferred provider",
                isOverridden  : override.preferredProvider != nil,
                inheritedLabel: "Inherited: whatever the composer has selected",
                onReset       : { save(override, \.preferredProvider, nil) }
            ) {
                Picker("Preferred provider", selection: Binding(
                    get: { override.preferredProvider },
                    set: { save(override, \.preferredProvider, $0) }
                )) {
                    Text("Inherit").tag(Optional<ModelProvider>.none)
                    ForEach(ModelProvider.allCases) { provider in
                        Text(provider.title).tag(Optional(provider))
                    }
                }
            }

            boolRow(
                "Send with ⌘Return",
                override : override,
                keyPath  : \.sendsWithCommandReturn,
                inherited: services.devicePreferences.sendsWithCommandReturn
            )
            boolRow(
                "Show message timestamps",
                override : override,
                keyPath  : \.showsTimes,
                inherited: services.devicePreferences.showsTimes
            )
            boolRow(
                "Expand tool steps automatically",
                override : override,
                keyPath  : \.opensToolSteps,
                inherited: services.devicePreferences.opensToolSteps
            )
        } header: {
            HStack {
                Text("Overrides · \(project.name)")
                Spacer()
                Button("Reset All Overrides") {
                    services.resetProjectOverride(for: project.id)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(override.isEmpty ? .tertiary : .secondary)
                .disabled(override.isEmpty)
            }
        } footer: {
            Text("A provider change applies to the next new chat. Permissions cannot be widened here; manage saved rules in Permissions & Diagnostics.")
        }
    }

    private var discoverySection: some View {
        Section {
            HStack {
                Button("Find my projects") {
                    Task { await findProjects() }
                }
                .disabled(isFinding)
                if isFinding {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            ForEach(newDiscoveries) { found in
                LabeledContent {
                    Button("Add") {
                        services.addProject(folderURL: found.url)
                    }
                    .controlSize(.small)
                } label: {
                    Text(found.name)
                    Text([found.source.badgeTitle, found.gitRemote, found.url.path(percentEncoded: false)]
                        .compactMap(\.self)
                        .joined(separator: " · "))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            if didSearch, !isFinding, newDiscoveries.isEmpty {
                Text("No new projects found. CoCo is sandboxed and may not be able to read those folders; use Choose Folder in the composer instead.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Discover")
        } footer: {
            Text("Only when you click: looks for Claude Code, Codex, and developer folders. It reads metadata, never credentials.")
        }
    }

    private func boolRow(
        _ title  : String,
        override : ProjectSettingsOverride,
        keyPath  : WritableKeyPath<ProjectSettingsOverride, Bool?>,
        inherited: Bool
    ) -> some View {
        let inheritedText = inherited ? "On" : "Off"
        return overrideRow(
            title         : title,
            isOverridden  : override[keyPath: keyPath] != nil,
            inheritedLabel: "Inherited: \(inheritedText)",
            onReset       : { save(override, keyPath, nil) }
        ) {
            Picker(title, selection: Binding(
                get: { override[keyPath: keyPath] },
                set: { save(override, keyPath, $0) }
            )) {
                Text("Inherit (\(inheritedText))").tag(Optional<Bool>.none)
                Text("On").tag(Optional(true))
                Text("Off").tag(Optional(false))
            }
        }
    }

    private func overrideRow<Control: View>(
        title               : String,
        isOverridden        : Bool,
        inheritedLabel      : String,
        onReset             : @escaping () -> Void,
        @ViewBuilder control: () -> Control
    ) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                if isOverridden {
                    Button("Reset", action: onReset)
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Reset \(title)")
                }
                control()
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(.primary)
                    .frame(width: 150)
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                StatusPill(
                    title: isOverridden ? "Overridden" : "Inherited",
                    color: isOverridden ? Color(services.activeTheme.accentColorName) : .secondary
                )
            }
            Text(inheritedLabel)
        }
    }

    private func save<Value>(
        _ override: ProjectSettingsOverride,
        _ keyPath : WritableKeyPath<ProjectSettingsOverride, Value>,
        _ value   : Value
    ) {
        var updated = override
        updated[keyPath: keyPath] = value
        services.saveProjectOverride(updated)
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
        .frame(width: 580, height: 660)
        .preferredColorScheme(.dark)
}
#endif
