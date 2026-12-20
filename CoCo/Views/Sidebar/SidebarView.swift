import SwiftUI

/// SidebarView lists projects as collapsible sections containing their conversation thread rows.
struct SidebarView: View {

    @Bindable
    var viewModel: SidebarViewModel

    var onNewChat: (() -> Void)? = nil

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.departureMarks)
    private var departureMarks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let sections = SidebarSection.sections(of: viewModel)

        ScrollView {
            LazyVStack(
                alignment: .leading,
                spacing  : 2
            ) {
                ForEach(sections) { section in
                    header(section)
                        .padding(.top, section.id == sections.first?.id ? 0 : SidebarMetrics.sectionGap)

                    if section.isExpanded {
                        rows(section)
                    }
                }
            }
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.bottom, SidebarMetrics.margin)
        }
        .scrollIndicators(departureMarks?.isCovering == true ? .hidden : .automatic)
        .scrollBounceBehavior(.basedOnSize)
        .overlay {
            if sections.isEmpty {
                if viewModel.isSearching {
                    noMatches
                } else {
                    Text("No projects yet")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 8) {
                SidebarSearchBar(
                    query       : $viewModel.searchQuery,
                    focusRequest: viewModel.searchFocusRequest
                )

                if let onNewChat {
                    SidebarNewChatButton(action: onNewChat)
                }
            }
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        // Over the system's own sidebar glass, so the column takes the theme and stays a material.
        .background(Color(theme.surfaceColorName).opacity(0.5).ignoresSafeArea())
    }

    private func header(_ section: SidebarSection) -> some View {
        SidebarSectionHeader(
            title      : section.project.name,
            threadCount: section.project.threads.count,
            isExpanded : section.isExpanded,
            onNewChat  : onNewChat.map { newChat in
                {
                    viewModel.draftProjectID = section.id
                    newChat()
                }
            }
        ) {
            withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.2)) {
                viewModel.toggleProject(section.id)
            }
        }
    }

    @ViewBuilder
    private func rows(_ section: SidebarSection) -> some View {
        if section.project.threads.isEmpty {
            Text("No chats yet")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .padding(.leading, SidebarMetrics.rowPadding + SidebarMetrics.rail + SidebarMetrics.railGap)
                .frame(height: 24)
        }
        ForEach(section.project.threads) { thread in
            SidebarThreadRow(
                thread    : thread,
                isSelected: viewModel.selectedThreadID == thread.id
            ) {
                viewModel.selectThread(thread.id)
            }
            .transition(.opacity)
        }
    }

    private var noMatches: some View {
        VStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16))
                .foregroundStyle(.tertiary)

            Text("No matching chats")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}

#if os(macOS)
#Preview("Sidebar · Dark") {
    SidebarView(
        viewModel: SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID())),
        onNewChat: {}
    )
    .frame(width: 240, height: 520)
    .preferredColorScheme(.dark)
}

#Preview("Sidebar · Light") {
    SidebarView(
        viewModel: SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID())),
        onNewChat: {}
    )
    .frame(width: 240, height: 520)
    .environment(\.cocoTheme, .solarized)
    .preferredColorScheme(.light)
}
#endif
