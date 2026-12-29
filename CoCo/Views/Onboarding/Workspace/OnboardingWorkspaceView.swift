#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// Second onboarding stage in two groups: the project folder, then what agents may do and use
/// (`COCO-007`). Stacked in a compact window, side by side in a wide one, and always as tall as the
/// stage: the project card is a drop target, so its size is useful.
struct OnboardingWorkspaceView: View {

    @Bindable
    var viewModel: OnboardingViewModel

    let isWide      : Bool
    /// Shared with the MCP screen, which opens out of the card that holds the servers.
    let boxNamespace: Namespace.ID?
    let onBack      : () -> Void
    /// Opens the MCP screen on the row of a server, or on the one that adds a server.
    let onManageMCP : (MCPServerConfig?) -> Void

    @State
    private var isFolderPickerPresented = false

    @State
    private var isDropTargeted = false

    @State
    private var hasSearchedProjects = false

    @State
    private var isAddingExtraFolder = false

    @State
    private var addedProjectPaths: Set<String> = []

    @State
    private var hoveredProjectID: String?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        OnboardingStageScaffold(
            title   : "Workspace & Tools",
            subtitle: "Choose a project, then decide what agents may do on their own.",
            backHelp: "Back to agents",
            onBack  : onBack
        ) { height in
            groups(height: height)
        }
        .fileImporter(
            isPresented            : $isFolderPickerPresented,
            allowedContentTypes    : [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let standardized = url.standardizedFileURL
                if isAddingExtraFolder {
                    viewModel.services.addProject(folderURL: standardized)
                    addedProjectPaths.insert(standardized.path)
                } else {
                    viewModel.selectWorkspace(standardized)
                }
            }
            isAddingExtraFolder = false
        }
        .onAppear {
            addedProjectPaths = Set(
                viewModel.services.knownProjects.compactMap { $0.folderURL?.standardizedFileURL.path }
            )
        }
        .task {
            await viewModel.reloadMCPServers()
        }
    }

    @ViewBuilder
    private func groups(height: CGFloat) -> some View {
        if isWide {
            HStack(
                alignment: .top,
                spacing  : OnboardingLayout.sectionSpacing
            ) {
                // Both columns stay bounded to the stage height; a long project list scrolls inside
                // its card instead of extending past the right column.
                projectSection(maxListHeight: max(180, height - 106))
                    .frame(maxHeight: height)
                    .onboardingEntrance(0)

                OnboardingFillLayout(minHeight: height) {
                    VStack(spacing: OnboardingLayout.sectionSpacing) {
                        agentAccessSection(isRoomy: OnboardingLayout.isRoomy(height))
                            .onboardingEntrance(1)
                        mcpSection
                    }
                }
            }
        } else {
            OnboardingFillLayout(minHeight: height) {
                VStack(spacing: OnboardingLayout.sectionSpacing) {
                    projectSection(maxListHeight: 240)
                        .onboardingEntrance(0)
                    agentAccessSection(isRoomy: false)
                        .onboardingEntrance(1)
                    mcpSection
                }
            }
        }
    }

    private static let heroHeight: CGFloat = 196

    private var disclosureAnimation: Animation {
        reducesMotion
            ? .linear(duration: 0.1)
            : .spring(response: 0.28, dampingFraction: 0.86)
    }

    // MARK: - Project

    private func projectSection(maxListHeight: CGFloat) -> some View {
        let listed = viewModel.listedProjects(limit: nil)

        return OnboardingSection(
            title      : "Project",
            fillsHeight: isWide
        ) {
            if let url = viewModel.selectedWorkspaceURL, !listed.isEmpty {
                selectedProjectRow(url)
            } else {
                projectHero
            }

            projectResults(
                listed,
                maxListHeight: maxListHeight
            )
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    // Skips the section title, which sits above the card.
                    .padding(.top, 26)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            return withAnimation(disclosureAnimation) {
                viewModel.selectWorkspace(url)
            }
        } isTargeted: { isTargeted in
            isDropTargeted = isTargeted
        }
    }

    /// The drop target, or the chosen project in the same place when there is no list to show.
    private var projectHero: some View {
        let url = viewModel.selectedWorkspaceURL

        return VStack(spacing: 14) {
            Image(systemName: url == nil ? "folder.badge.plus" : "folder.fill")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(Color.primary.opacity(0.75))
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(url?.lastPathComponent ?? "Drop a project folder here")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(url.map { abbreviatedPath($0.path) } ?? "Agents start in the folder you choose.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)

            HStack(spacing: 8) {
                if url == nil || !hasSearchedProjects {
                    findProjectsButton
                }

                Button(url == nil ? "Choose Folder…" : "Change…") {
                    isFolderPickerPresented = true
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.primary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(OnboardingLayout.cardInset)
        .frame(
            maxWidth : .infinity,
            minHeight: Self.heroHeight - 20,
            maxHeight: .infinity
        )
        .background {
            dropOutline
        }
        .padding(10)
    }

    private var dropOutline: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(
                Color.primary.opacity(0.16),
                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
            )
    }

    private func selectedProjectRow(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color.primary.opacity(0.85))
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(
                alignment: .leading,
                spacing  : 2
            ) {
                Text(url.lastPathComponent)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(abbreviatedPath(url.path))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            if hasSearchedProjects {
                OnboardingIconButton(
                    symbol: "folder.badge.plus",
                    help  : "Add another project folder…"
                ) {
                    isAddingExtraFolder = true
                    isFolderPickerPresented = true
                }
            } else {
                findProjectsButton
                    .controlSize(.small)
            }

            Button("Change…") {
                isAddingExtraFolder = false
                isFolderPickerPresented = true
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.primary)
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected project \(url.lastPathComponent)")
    }

    private var findProjectsButton: some View {
        Button {
            Task {
                await viewModel.findLocalProjects()
                withAnimation(disclosureAnimation) {
                    hasSearchedProjects = true
                }
            }
        } label: {
            ZStack {
                Text("Find My Projects")
                    .opacity(viewModel.isFindingProjects ? 0 : 1)

                if viewModel.isFindingProjects {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .disabled(viewModel.isFindingProjects)
        .help("Looks in Claude Code and Codex history and your usual developer folders")
    }

    @ViewBuilder
    private func projectResults(
        _ listed     : [DiscoveredProject],
        maxListHeight: CGFloat
    ) -> some View {
        if hasSearchedProjects, !viewModel.isFindingProjects, viewModel.discoveredProjects.isEmpty {
            rowDivider

            Text("No projects found in Claude Code, Codex, or your usual developer folders.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, OnboardingLayout.cardInset)
                .padding(.vertical, 12)
        }

        if !listed.isEmpty {
            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(listed.enumerated()), id: \.element.id) { index, project in
                        if index > 0 {
                            rowDivider
                        }
                        projectRow(
                            project,
                            isLast: index == listed.count - 1
                        )
                    }
                }
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: isWide ? .infinity : maxListHeight)
        }
    }

    private func projectRow(
        _ project: DiscoveredProject,
        isLast   : Bool
    ) -> some View {
        let isHovered = hoveredProjectID == project.id
        let isAdded   = addedProjectPaths.contains(project.url.standardizedFileURL.path)
        let rowShape  = UnevenRoundedRectangle(
            topLeadingRadius    : 0,
            bottomLeadingRadius : isLast ? 12 : 0,
            bottomTrailingRadius: isLast ? 12 : 0,
            topTrailingRadius   : 0,
            style               : .continuous
        )

        return HStack(spacing: 10) {
            Button {
                withAnimation(disclosureAnimation) {
                    viewModel.selectedWorkspaceURL = project.url
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                        .accessibilityHidden(true)

                    VStack(
                        alignment: .leading,
                        spacing  : 2
                    ) {
                        HStack(spacing: 6) {
                            Text(project.name)
                                .font(.callout.weight(.medium))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)

                            if let badge = project.source.badgeTitle {
                                StatusPill(title: badge, color: .primary)
                            }

                            if project.recentSessionCount > 0 {
                                Text("\(project.recentSessionCount) session\(project.recentSessionCount == 1 ? "" : "s")")
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                                    .fixedSize()
                            }
                        }

                        Text(
                            [project.gitRemote, abbreviatedPath(project.url.path)]
                                .compactMap { $0 }
                                .joined(separator: " · ")
                        )
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Use \(project.name)")

            OnboardingIconButton(
                symbol    : isAdded ? "checkmark.circle.fill" : "plus.circle",
                help      : isAdded ? "Added to projects" : "Add to CoCo projects",
                isDisabled: isAdded
            ) {
                viewModel.services.addProject(folderURL: project.url)
                withAnimation(disclosureAnimation) {
                    _ = addedProjectPaths.insert(project.url.standardizedFileURL.path)
                }
            }
            .contentTransition(.symbolEffect(.replace))
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(isHovered ? 0.04 : 0), in: rowShape)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                if hovering {
                    hoveredProjectID = project.id
                } else if hoveredProjectID == project.id {
                    hoveredProjectID = nil
                }
            }
        }
    }

    // MARK: - Agent Access

    private func agentAccessSection(isRoomy: Bool) -> some View {
        let padding: CGFloat = isRoomy ? 18 : 12

        return OnboardingSection(title: "Agent Access") {
            permissionRow(
                .askEveryTime,
                explanation    : "CoCo asks you each time an agent requests permission.",
                verticalPadding: padding
            )
            rowDivider
            permissionRow(
                .allowSafeReads,
                explanation    : "Requests to read files are approved for you. Writes, commands and external calls still ask.",
                verticalPadding: padding
            )

            if isRoomy {
                Divider()
                outcomeRows
            }
        }
    }

    /// What the selected option means for each kind of request, as `ProviderPermissionPolicy` applies it.
    private var outcomeRows: some View {
        let allowsReads = viewModel.defaultPermissionMode == .allowSafeReads

        return VStack(spacing: 16) {
            outcomeRow("Read files", symbol: "doc.text", isAllowed: allowsReads)
            outcomeRow("Edit, move or delete files", symbol: "pencil", isAllowed: false)
            outcomeRow("Run commands", symbol: "terminal", isAllowed: false)
            outcomeRow("Reach external services", symbol: "network", isAllowed: false)
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .padding(.vertical, 18)
        .background(
            Color.primary.opacity(0.025),
            in: UnevenRoundedRectangle(
                topLeadingRadius    : 0,
                bottomLeadingRadius : 12,
                bottomTrailingRadius: 12,
                topTrailingRadius   : 0,
                style               : .continuous
            )
        )
    }

    private func outcomeRow(
        _ title  : String,
        symbol   : String,
        isAllowed: Bool
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)

            Text(title)
                .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            // The longer of the two sets the width, so the letters change in place instead of shifting
            // as its width changes.
            Text("Asks you")
                .fontWeight(.medium)
                .hidden()
                .overlay(alignment: .leading) {
                    MetalBlurText(
                        isAllowed ? "Allowed" : "Asks you",
                        font     : .systemFont(
                            ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize,
                            weight: .medium
                        ),
                        textColor: isAllowed ? Color.primary : Color.secondary,
                        duration : 0.42
                    )
                    .fixedSize()
                }
        }
        .font(.callout)
        .animation(.easeOut(duration: 0.12), value: isAllowed)
        .accessibilityElement(children: .combine)
    }

    private func permissionRow(
        _ mode         : OnboardingViewModel.DefaultPermissionMode,
        explanation    : String,
        verticalPadding: CGFloat
    ) -> some View {
        let isSelected = viewModel.defaultPermissionMode == mode

        return Button {
            viewModel.defaultPermissionMode = mode
        } label: {
            HStack(
                alignment: .center,
                spacing  : 12
            ) {
                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(mode.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.primary)

                    Text(explanation)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(Color.primary.opacity(isSelected ? 0.9 : 0.3))
            }
            .padding(.horizontal, OnboardingLayout.cardInset)
            .padding(.vertical, verticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title). \(explanation)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - MCP

    /// Calm placeholder when no servers are configured yet, or the live list with a quick link
    /// into the full MCP screen.
    private var mcpSection: some View {
        let servers = viewModel.configuredMCPServers

        return OnboardingSection(
            title       : "MCP Servers",
            fillsHeight : isWide && servers.isEmpty,
            boxNamespace: boxNamespace
        ) {
            if servers.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .accessibilityHidden(true)

                    VStack(spacing: 3) {
                        Text("No MCP servers yet")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary)

                        Text("Optional. Connect tools over stdio, HTTP, or SSE when you need them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    Button("Add Server") {
                        onManageMCP(nil)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(.primary)
                    .padding(.top, 2)
                }
                .padding(OnboardingLayout.cardInset)
                .frame(maxWidth: .infinity, minHeight: 132, maxHeight: isWide ? .infinity : nil)
            } else {
                ForEach(servers) { server in
                    OnboardingMCPServerRow(
                        server  : server,
                        onToggle: {
                            Task { await viewModel.toggleMCPServer(server.id) }
                        },
                        onEdit  : { onManageMCP(server) }
                    )
                    rowDivider
                }
                OnboardingMCPAddRow(
                    isListEmpty: false,
                    isFirst    : false,
                    onOpen     : { onManageMCP(nil) }
                )
            }
        }
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, OnboardingLayout.cardInset)
    }

    // MARK: - Helpers

    private func abbreviatedPath(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
#endif
