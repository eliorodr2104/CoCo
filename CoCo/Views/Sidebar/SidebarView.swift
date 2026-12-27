import SwiftUI

/// The projects and their chats, as a tree. Only the rows on screen exist, each at the place it was given with the list.
/// The files of a project can lie over them, in the same column and under the same toolbar.
struct SidebarView: View {

    private static let band : CGFloat = 240
    /// How far the chats and the files go aside for each other.
    private static let shift: CGFloat = 14

    @Bindable
    var viewModel: SidebarViewModel

    var onNewChat: (() -> Void)? = nil
    /// Deletes a thread, once the person has confirmed it.
    var onDeleteThread: ((UUID) -> Void)? = nil
    /// How many terminals of a chat still run, which end with it.
    var runningTerminals: (UUID) -> Int = { _ in 0 }
    /// What is there in place of the chats, which stay as they are meanwhile.
    var files: AnyView?

    @State
    private var threadToDelete: SidebarThread?

    /// The chat under the pointer.
    @State
    private var hoveredID: UUID?

    /// The part of the list that is drawn, in bands so that scrolling does not ask for it at each step.
    @State
    private var bands = 0 ... 4

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.departureMarks)
    private var departureMarks

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    #if DEBUG && os(macOS)
    @Environment(DebugPreviewState.self)
    private var debugPreview: DebugPreviewState?
    #endif

    /// Light moves only where it is looked at, and where things may move.
    private var isAlive: Bool { appearsActive && !reducesMotion && files == nil }

    var body: some View {
        chats
            .opacity(files == nil ? 1 : 0)
            .offset(x: files == nil || reducesMotion ? 0 : -Self.shift)
            // Neither the pointer nor the keyboard finds them under the files.
            .allowsHitTesting(files == nil)
            .disabled(files != nil)
            .accessibilityHidden(files != nil)
            .overlay {
                if let files {
                    files.transition(reducesMotion ? .opacity : .opacity.combined(with: .offset(x: Self.shift)))
                }
            }
            .animation(reducesMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.28), value: files == nil)
            .safeAreaInset(edge: .top, spacing: 0) { top }
            // Over the system's own sidebar glass, so the column takes the theme and stays a material.
            .background(Color(theme.surfaceColorName).opacity(0.5).ignoresSafeArea())
            .onChange(of: isAlive, initial: true) { viewModel.takeLight(isAlive) }
            .onDisappear {
                viewModel.takeLight(false)
                viewModel.toolbarSlot = .zero
            }
            .task {
                // What was today is not any more.
                for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in () }) {
                    viewModel.list()
                }
            }
            #if DEBUG && os(macOS)
            .onChange(of: debugPreview?.sheens) {
                debugPreview?.flashReply(in: viewModel)
            }
            #endif
    }

    private var chats: some View {
        ScrollView {
            VStack(spacing: 0) {
                list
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
        .onScrollGeometryChange(for: ClosedRange<Int>.self) { geometry in
            let top    = max(geometry.visibleRect.minY, 0)
            let bottom = max(geometry.visibleRect.maxY, top)
            return Int(top / Self.band) ... Int(bottom / Self.band)
        } action: { _, shown in
            bands = max(shown.lowerBound - 1, 0) ... shown.upperBound + 1
        }
        .overlay {
            if viewModel.rows.isEmpty, !showsSampleThread {
                if viewModel.filter.isActive {
                    noMatches
                } else {
                    Text("No projects yet")
                        .font(.system(size: 12))
                        .foregroundStyle(SidebarInk.quiet)
                }
            }
        }
        .confirmationDialog(
            "Delete “\(threadToDelete?.title ?? "")”?",
            isPresented: Binding(get: { threadToDelete != nil }, set: { if !$0 { threadToDelete = nil } }),
            presenting : threadToDelete
        ) { thread in
            Button(deleteAction(for: thread), role: .destructive) {
                onDeleteThread?(thread.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { thread in
            Text(deleteMessage(for: thread))
        }
    }

    private func deleteAction(for thread: SidebarThread) -> String {
        #if os(macOS)
        let running = runningTerminals(thread.id)
        if running > 0 { return TerminalsWarning.deleteChat.action(for: running) }
        #endif
        return "Delete"
    }

    private func deleteMessage(for thread: SidebarThread) -> String {
        let message = "Its messages are removed from CoCo and can’t be recovered. If the agent is still working, it is stopped."
        #if os(macOS)
        let running = runningTerminals(thread.id)
        if running > 0 {
            return "\(TerminalsWarning.deleteChat.title(for: running)). \(TerminalsWarning.deleteChat.message(for: running)) \(message)"
        }
        #endif
        return message
    }

    private var showsSampleThread: Bool {
        #if DEBUG && os(macOS)
        debugPreview?.sampleThread != nil
        #else
        false
        #endif
    }

    // MARK: The list

    private var list: some View {
        let height = viewModel.rows.last.map { $0.y + $0.height } ?? 0

        return ZStack(alignment: .topLeading) {
            ForEach(viewModel.rows.filter { $0.y + $0.height > window.lowerBound && $0.y < window.upperBound }) { row in
                view(of: row)
                    .frame(height: row.height, alignment: .bottom)
                    .offset(y: row.y)
                    .transition(.opacity.animation(.easeOut(duration: 0.12)))
            }

            SidebarTree(model: viewModel, window: window, hoveredID: hoveredID, isStill: reducesMotion)

            #if os(macOS)
            SidebarSapView(
                rows     : viewModel.rows,
                lights   : viewModel.lights,
                isAlive  : isAlive,
                isDimmed : viewModel.isDimmed,
                onArrival: viewModel.finishLight
            )
            .frame(height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            #endif
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.26), value: viewModel.rows.map(\.id))
    }

    private var window: ClosedRange<CGFloat> {
        CGFloat(bands.lowerBound) * Self.band ... CGFloat(bands.upperBound + 1) * Self.band
    }

    @ViewBuilder
    private func view(of row: SidebarRow) -> some View {
        switch row.content {
            case .group(let group):
                SidebarProjectHeader(
                    group    : group,
                    isLit    : group.isExpanded && viewModel.rows.contains { $0.id == hoveredID && $0.groupID == row.id },
                    onNewChat: group.kind != .project ? nil : onNewChat.map { newChat in
                        {
                            viewModel.draftProjectID = row.id
                            newChat()
                        }
                    }
                ) {
                    viewModel.toggleProject(row.id)
                }
            case .chat(let thread, let project, _):
                SidebarThreadRow(
                    thread    : thread,
                    project   : project,
                    isSelected: viewModel.selectedThreadID == thread.id,
                    isHovered : hoveredID == thread.id,
                    isDimmed  : viewModel.isDimmed(thread),
                    replies   : viewModel.replies[thread.id] ?? 0,
                    onHover   : { hover(thread.id, isInside: $0) },
                    onPin     : { viewModel.setPinned(!thread.isPinned, for: thread.id) },
                    onArchive : { viewModel.setArchived(!thread.isArchived, for: thread.id) },
                    onDelete  : onDeleteThread == nil ? nil : { threadToDelete = thread }
                ) {
                    viewModel.selectThread(thread.id)
                }
            case .note(let words):
                Text(words)
                    .font(.system(size: 12))
                    .foregroundStyle(SidebarInk.quiet)
                    .padding(.leading, SidebarMetrics.rowPadding + SidebarBranch.column)
                    .frame(height: SidebarRow.noteHeight)
        }
    }

    private func hover(
        _ id    : UUID,
        isInside: Bool
    ) {
        if isInside {
            hoveredID = id
        } else if hoveredID == id {
            hoveredID = nil
        }
    }

    // MARK: Over the list

    /// The toolbar itself is over the split view: see `SidebarToolbarLayer`.
    private var top: some View {
        // The panel says it while it is open.
        let showsWaiting = !viewModel.hiddenWaiting.isEmpty && !viewModel.showsFilters && files == nil

        return VStack(spacing: 8) {
            Color.clear
                .frame(height: SidebarMetrics.controlHeight)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewModel.toolbarSlot = $0 }
            // A filter never hides that somebody waits for the person.
            if showsWaiting {
                SidebarWaitingNote(count: viewModel.hiddenWaiting.count, action: viewModel.revealWaiting)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, SidebarMetrics.margin)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .animation(reducesMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.26), value: showsWaiting)
    }

    private var noMatches: some View {
        VStack(spacing: 8) {
            Text("No matching chats")
                .font(.system(size: 12))
                .foregroundStyle(SidebarInk.quiet)
            Button("Clear Filters") { viewModel.filter = SidebarFilter() }
                .controlSize(.small)
        }
    }
}

#if os(macOS)
#Preview("Sidebar · Dark") {
    SidebarView(
        viewModel: SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID())),
        onNewChat: {}
    )
    .frame(width: 272, height: 520)
    .preferredColorScheme(.dark)
}

#Preview("Sidebar · Light") {
    SidebarView(
        viewModel: SidebarViewModel(projects: SidebarViewModel.makeSampleProjects(primaryThreadID: UUID())),
        onNewChat: {}
    )
    .frame(width: 272, height: 520)
    .environment(\.cocoTheme, .solarized)
    .preferredColorScheme(.light)
}
#endif
