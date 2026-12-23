import SwiftUI

/// SidebarView lists projects as collapsible sections containing their conversation thread rows.
struct SidebarView: View {

    @Bindable
    var viewModel: SidebarViewModel

    var onNewChat: (() -> Void)? = nil
    /// Deletes a thread, once the person has confirmed it.
    var onDeleteThread: ((UUID) -> Void)? = nil

    @State
    private var threadToDelete: SidebarThread?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.departureMarks)
    private var departureMarks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    #if DEBUG && os(macOS)
    @Environment(DebugPreviewState.self)
    private var debugPreview: DebugPreviewState?
    #endif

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
                #if DEBUG && os(macOS)
                if let sample = debugPreview?.sampleThread {
                    SidebarThreadRow(
                        thread    : sample,
                        isSelected: false,
                        replies   : viewModel.replies[sample.id] ?? 0
                    ) {}
                    .transition(.opacity)
                }
                #endif
            }
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.bottom, SidebarMetrics.margin)
        }
        .scrollIndicators(departureMarks?.isCovering == true ? .hidden : .automatic)
        .scrollBounceBehavior(.basedOnSize)
        .overlay {
            if sections.isEmpty, !showsSampleThread {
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
        .confirmationDialog(
            "Delete “\(threadToDelete?.title ?? "")”?",
            isPresented: Binding(get: { threadToDelete != nil }, set: { if !$0 { threadToDelete = nil } }),
            presenting : threadToDelete
        ) { thread in
            Button("Delete", role: .destructive) {
                onDeleteThread?(thread.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its messages are removed from CoCo and can’t be recovered. If the agent is still working, it is stopped.")
        }
        // Over the system's own sidebar glass, so the column takes the theme and stays a material.
        .background(Color(theme.surfaceColorName).opacity(0.5).ignoresSafeArea())
        #if DEBUG && os(macOS)
        .onChange(of: debugPreview?.sheens) {
            debugPreview?.flashReply(in: viewModel)
        }
        #endif
    }

    private var showsSampleThread: Bool {
        #if DEBUG && os(macOS)
        debugPreview?.sampleThread != nil
        #else
        false
        #endif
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
                isSelected: viewModel.selectedThreadID == thread.id,
                replies   : viewModel.replies[thread.id] ?? 0,
                onDelete  : onDeleteThread == nil ? nil : { threadToDelete = thread }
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
