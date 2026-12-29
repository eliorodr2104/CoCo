#if os(macOS)
import AppKit
import SwiftUI

/// Full-window onboarding in three sequential stages: the providers in their light, workspace
/// and tools, then appearance and editor font (`COCO-007`).
struct OnboardingView: View {

    @Bindable
    var viewModel: OnboardingViewModel

    /// Shows the finished welcome screen at once.
    var skipsArrival = false

    let onFinish: (_ workspaceURL: URL?) -> Void

    @Namespace
    private var iconNamespace

    @Namespace
    private var boxNamespace

    /// The current screen opened out of a box of the previous one instead of replacing it.
    @State
    private var entersInParts = false

    @FocusState
    private var isKeyboardFocused: Bool

    // The arrival plays once per presentation: this state outlives trips to the other stages.
    @State
    private var arrival: OnboardingArrival = .hidden

    @State
    private var isArrivalSkipped = false

    @State
    private var descentStart: Date?

    /// The tile coming back from the detail screen has not reached its place yet.
    @State
    private var isLanding = false

    /// Provider described by the status line: the focused one, once the user has moved the focus.
    @State
    private var statusProvider: ModelProvider?

    /// Counts interactions, which keep the ambient light drifting.
    @State
    private var activity = 0

    // Measured below the title bar, unlike the light field, which starts at the window's top edge.
    @State
    private var stageFrame: CGRect = .zero

    @State
    private var identityCenter: CGPoint?

    /// Size of the window when the light's place was last measured.
    @State
    private var measuredSize: CGSize = .zero

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        ZStack {
            Color(theme.groundColorName)
                .ignoresSafeArea()

            GeometryReader { proxy in
                let size = proxy.size
                // The light starts at the window's top edge, the stages below its title bar.
                let top  = proxy.safeAreaInsets.top

                ZStack {
                    if !reducesTransparency {
                        OnboardingLightField(
                            pose      : lightPose(in: size, top: top),
                            descent   : descent(in: size, top: top),
                            isArriving: arrival < .settled,
                            activity  : activity,
                            sizes     : [size, measuredSize]
                        )
                        .ignoresSafeArea()
                    }

                    VStack(spacing: 0) {
                        stage(
                            size   : size,
                            descent: descent(in: size, top: top)
                        )

                        OnboardingFooter(
                            viewModel    : viewModel,
                            showsDivider : viewModel.phase != .switcher,
                            usesReturnKey: viewModel.phase != .switcher,
                            onAction     : perform
                        )
                    }
                    .frame(
                        width : size.width,
                        height: size.height
                    )
                    .coordinateSpace(OnboardingPlacement.space)
                }
                .onChange(of: size) {
                    // The agents' screens measure themselves, and are only up to date once they have.
                    if viewModel.currentStage != .agents {
                        measuredSize = size
                    }
                }
            }
        }
        .environment(\.terminalRegistry, viewModel.services.terminals)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onChange(of: viewModel.appearanceChoice) {
            viewModel.applyAppearance()
        }
        .frame(
            minWidth   : 680,
            idealWidth : 720,
            minHeight  : 600,
            idealHeight: 680
        )
        .task {
            await viewModel.refreshDiscovery()
        }
        .task {
            await playArrival()
        }
        // Key presses only reach a view that holds focus; without this the arrows do nothing
        // until a control is clicked.
        .focusable()
        .focusEffectDisabled()
        .focused($isKeyboardFocused)
        .onAppear {
            isKeyboardFocused = true
            viewModel.holdFocus(against: NSEvent.mouseLocation)
            // Without transparency there is no light to come down, so nothing waits for it.
            if skipsArrival || reducesMotion || reducesTransparency {
                skipArrival()
            }
        }
        .onChange(of: viewModel.phase) {
            isKeyboardFocused = true
            statusProvider    = nil
            viewModel.holdFocus(against: NSEvent.mouseLocation)
            activity += 1
        }
        .onKeyPress(.leftArrow) { moveFocus { viewModel.moveFocus(by: -1) } }
        .onKeyPress(.rightArrow) { moveFocus { viewModel.moveFocus(by: 1) } }
        .onKeyPress(.upArrow) { moveFocus { viewModel.moveFocusToRow(below: false) } }
        .onKeyPress(.downArrow) { moveFocus { viewModel.moveFocusToRow(below: true) } }
        .onKeyPress(.return) {
            guard case .switcher = viewModel.phase else { return .ignored }
            select(viewModel.focusedProvider)
            return .handled
        }
        .onKeyPress(.escape) {
            guard viewModel.phase != .switcher else { return .ignored }
            // Escape leaves the row being written before it leaves the screen.
            if viewModel.phase == .mcp, viewModel.isMCPEditorOpen {
                viewModel.closeMCPEditor()
            } else {
                goBack()
            }
            return .handled
        }
        // Any other key only cuts the arrival short.
        .onKeyPress { _ in
            skipArrival()
            return .ignored
        }
    }

    // MARK: - Stages

    private func stage(
        size   : CGSize,
        descent: OnboardingDescent
    ) -> some View {
        let isWide = OnboardingLayout.isWide(size.width)

        return Group {
            switch viewModel.phase {
            case .switcher:
                OnboardingWelcomeView(
                    viewModel     : viewModel,
                    metrics       : .fitting(size),
                    arrival       : arrival,
                    isInstant     : isArrivalSkipped || reducesMotion,
                    descent       : descent,
                    isLanding     : isLanding,
                    namespace     : iconNamespace,
                    onHover       : hover,
                    onSelect      : select,
                    onPlacement   : { placement in
                        stageFrame   = placement.frame
                        measuredSize = placement.windowSize
                    },
                    statusProvider: statusProvider
                )
                .contentShape(Rectangle())
                .simultaneousGesture(
                    TapGesture().onEnded(skipArrival)
                )
                .transition(morphTransition)
            case .detail(let provider):
                OnboardingProviderDetailView(
                    viewModel       : viewModel,
                    provider        : provider,
                    isWide          : isWide,
                    iconNamespace   : iconNamespace,
                    onPlacement     : { placement in
                        identityCenter = CGPoint(x: placement.frame.midX, y: placement.frame.midY)
                        measuredSize   = placement.windowSize
                    },
                    onDone          : goBack
                )
                .transition(morphTransition)
            case .workspace:
                OnboardingWorkspaceView(
                    viewModel   : viewModel,
                    isWide      : isWide,
                    boxNamespace: reducesMotion ? nil : boxNamespace,
                    onBack      : goBack,
                    onManageMCP : { server in
                        openMCP(on: server)
                    }
                )
                .transition(boxTransition)
            case .mcp:
                OnboardingMCPView(
                    viewModel   : viewModel,
                    isWide      : isWide,
                    boxNamespace: reducesMotion ? nil : boxNamespace,
                    onBack      : goBack
                )
                .transition(boxTransition)
            case .theme:
                OnboardingThemeView(
                    viewModel: viewModel,
                    isWide   : isWide,
                    onBack   : goBack
                )
                .transition(stageTransition)
            }
        }
        .environment(\.onboardingEntersInParts, entersInParts)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Up to the window's edge: the horizon comes down from behind the title bar.
        .mask {
            Rectangle()
                .ignoresSafeArea()
        }
    }

    private var stageAnimation: Animation {
        reducesMotion
            ? .linear(duration: 0.12)
            : .spring(response: 0.36, dampingFraction: 0.90)
    }

    /// Slightly longer than a stage change: the tile travels and grows on the way.
    private var morphAnimation: Animation {
        reducesMotion
            ? .linear(duration: 0.12)
            : .spring(response: 0.42, dampingFraction: 0.86)
    }

    /// The screens trade places early in the morph, so their text barely overlaps while the
    /// tile is still on its way.
    private var morphTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: reducesMotion ? 0.12 : 0.18)),
            removal  : .opacity.animation(.easeOut(duration: reducesMotion ? 0.12 : 0.14))
        )
    }

    private var stageTransition: AnyTransition {
        reducesMotion
            ? .opacity
            : .asymmetric(
                insertion: .offset(y: 14).combined(with: .opacity),
                removal  : .opacity
            )
    }

    /// A screen opened from a box is there from the first frame, its box still as large as the old
    /// one, and brings its pieces in by itself. The old pieces leave before the box has moved much.
    private var boxTransition: AnyTransition {
        reducesMotion
            ? .opacity
            : .asymmetric(
                insertion: entersInParts ? .identity : .offset(y: 14).combined(with: .opacity),
                removal  : .opacity.animation(.easeOut(duration: 0.08))
            )
    }

    // MARK: - Actions

    private func perform(_ action: OnboardingFooterAction) {
        switch action {
        case .openWorkspace:
            advance { viewModel.goToWorkspace() }
        case .openAppearance:
            advance { viewModel.goToTheme() }
        case .start:
            viewModel.complete(skipped: false)
            onFinish(viewModel.selectedWorkspaceURL)
        case .saveServer:
            Task { await viewModel.saveMCPDraft() }
        case .closeServers:
            goBack()
        case .connectACP:
            if case .detail(let provider) = viewModel.phase {
                viewModel.connectWithACP(provider)
            }
        case .provider(let step):
            if case .detail(let provider) = viewModel.phase {
                perform(step, for: provider)
            }
        case .connectingACP:
            break
        }
    }

    private func perform(
        _ step      : OnboardingPrimaryAction,
        for provider: ModelProvider
    ) {
        switch step {
        case .checkAgain:
            Task { await viewModel.refreshDiscovery() }
        case .saveKey:
            viewModel.saveAPIKey(for: provider)
        case .verify:
            viewModel.verifyConnection(for: provider)
        case .verifying:
            break
        case .done:
            goBack()
        }
    }

    private func select(_ provider: ModelProvider) {
        skipArrival()
        withAnimation(morphAnimation) {
            viewModel.selectProvider(provider)
        }
    }

    private func advance(_ change: () -> Void) {
        skipArrival()
        entersInParts = false
        withAnimation(stageAnimation, change)
    }

    /// The list arrives as it was, and the row opens in it once it is on screen.
    private func openMCP(on server: MCPServerConfig?) {
        openBox { viewModel.goToMCP() }
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            guard viewModel.phase == .mcp else { return }
            viewModel.openMCPEditor(server)
        }
    }

    /// Between Workspace & Tools and the MCP list, which are one box changing size.
    private func openBox(_ change: () -> Void) {
        entersInParts = !reducesMotion
        withAnimation(reducesMotion ? stageAnimation : .onboardingBox, change)
    }

    private func goBack() {
        if viewModel.phase == .mcp {
            openBox { viewModel.goBack() }
            return
        }
        entersInParts = false
        guard case .detail = viewModel.phase else {
            withAnimation(stageAnimation) {
                viewModel.goBack()
            }
            return
        }
        isLanding = true
        withAnimation(morphAnimation) {
            viewModel.goBack()
        } completion: {
            isLanding = false
        }
    }

    private func moveFocus(_ move: () -> Void) -> KeyPress.Result {
        guard case .switcher = viewModel.phase else { return .ignored }
        skipArrival()
        move()
        statusProvider = viewModel.focusedProvider
        viewModel.holdFocus(against: NSEvent.mouseLocation)
        activity += 1
        return .handled
    }

    private func hover(_ provider: ModelProvider) {
        guard viewModel.hover(provider, pointer: NSEvent.mouseLocation),
              statusProvider != provider else { return }

        statusProvider = provider
        activity += 1
    }

    // MARK: - Arrival

    private func playArrival() async {
        let clock = ContinuousClock()
        let start = clock.now
        for beat in OnboardingArrival.allCases where beat > .hidden {
            try? await clock.sleep(until: start + beat.startTime)
            // Skipping jumps straight to the last beat, which ends this loop.
            guard !Task.isCancelled, arrival < beat else { return }
            arrival = beat
            if beat == .descending {
                descentStart = .now
            }
        }
    }

    private func skipArrival() {
        guard arrival != .settled else { return }
        isArrivalSkipped = true
        arrival          = .settled
        // Only the skip itself is instant; later status changes animate as usual.
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            isArrivalSkipped = false
        }
    }

    // MARK: - Light

    private func descent(
        in size: CGSize,
        top    : CGFloat
    ) -> OnboardingDescent {
        OnboardingDescent(
            start : descentStart,
            height: top + stageFrame.minY + OnboardingWelcomeMetrics.fitting(size).horizonOffset
        )
    }

    private func lightPose(
        in size: CGSize,
        top    : CGFloat
    ) -> OnboardingLightPose {
        let isDark  = colorScheme == .dark
        let maximum = OnboardingLightPose.maximumIntensity(isDark: isDark)

        switch viewModel.phase {
        case .switcher:
            let metrics = OnboardingWelcomeMetrics.fitting(size)
            // Leans toward the focused provider, but stays centered while it comes down.
            let lean = arrival < .settling
                ? 0
                : metrics.tileFrame(of: viewModel.focusedProvider)
                    .map { ($0.midX - metrics.horizontalPadding - metrics.span / 2) * 0.35 } ?? 0

            return OnboardingLightPose(
                center   : stageFrame.isEmpty
                    ? CGPoint(x: size.width / 2, y: size.height * 0.42)
                    : CGPoint(x: stageFrame.midX + lean, y: top + stageFrame.minY + metrics.horizonOffset),
                radius   : metrics.span * 0.72,
                horizon  : 1,
                intensity: maximum
            )
        case .detail:
            return OnboardingLightPose(
                center   : identityCenter.map { CGPoint(x: $0.x, y: $0.y + top) }
                    ?? CGPoint(x: size.width * 0.22, y: size.height * 0.38),
                radius   : 150,
                horizon  : 0,
                intensity: maximum * 0.8
            )
        case .workspace, .mcp:
            return OnboardingLightPose(
                center   : CGPoint(x: size.width / 2, y: 0),
                radius   : size.width * 0.55,
                horizon  : 0,
                intensity: maximum * 0.4
            )
        case .theme:
            return OnboardingLightPose(
                center   : CGPoint(x: size.width * 0.3, y: size.height * 0.5),
                radius   : size.width * 0.38,
                horizon  : 0,
                intensity: maximum * 0.7
            )
        }
    }
}

private extension OnboardingViewModel {

    static func makePreviewModel(
        phase       : Phase = .switcher,
        appearance  : AppearanceChoice = .dark,
        isEditingMCP: Bool = false
    ) -> OnboardingViewModel {
        let model = OnboardingViewModel(
            services: .makePreviewServices(),
            stateURL: nil
        )
        model.phase              = phase
        model.preservesSeededMCP = true
        model.appearanceChoice   = appearance
        model.profiles           = ProviderProfile.defaultProfiles
        model.discoveryByProvider = [
            .claudeCode: ProviderDiscoveryResult(
                provider    : .claudeCode,
                bridge      : .claudeCLI,
                displayName : "Claude Code CLI",
                executable  : "claude",
                resolvedPath: "/Users/developer/.local/bin/claude",
                status      : .ready,
                loginStatus : .authenticated,
                loginHint   : "claude"
            ),
            .codex: ProviderDiscoveryResult(
                provider    : .codex,
                bridge      : .codexCLI,
                displayName : "Codex CLI",
                executable  : "codex",
                resolvedPath: "/opt/homebrew/bin/codex",
                status      : .ready,
                loginStatus : .authenticated,
                loginHint   : "codex login"
            ),
            .antigravity: ProviderDiscoveryResult(
                provider    : .antigravity,
                bridge      : .acp,
                displayName : "Antigravity (ACP)",
                executable  : "agy",
                resolvedPath: "/opt/homebrew/bin/agy",
                status      : .ready,
                loginStatus : .required,
                loginHint   : "agy acp --login"
            ),
        ]
        model.handshakeByProvider = [
            .claudeCode : .ready(agentName: "Claude Code CLI"),
            .antigravity: .needsLogin(message: "Authentication required"),
        ]
        model.selectedWorkspaceURL = URL(fileURLWithPath: "/Users/developer/Projects/CoCo")
        model.configuredMCPServers = [
            MCPServerConfig(
                name     : "xcode",
                transport: .stdio(command: "xcode-mcp", args: [], env: [:]),
                isEnabled: true
            ),
        ]
        if let docsURL = URL(string: "https://docs.example.com/mcp") {
            model.configuredMCPServers.append(
                MCPServerConfig(
                    name     : "docs",
                    transport: .http(url: docsURL, headers: [:]),
                    isEnabled: true
                )
            )
        }
        if isEditingMCP {
            model.openMCPEditor(model.configuredMCPServers.first)
        }
        return model
    }
}

#Preview("Onboarding · Welcome") {
    OnboardingView(
        viewModel   : .makePreviewModel(phase: .switcher),
        skipsArrival: true,
        onFinish    : { _ in }
    )
}

#Preview("Onboarding · Welcome (Light)") {
    OnboardingView(
        viewModel   : .makePreviewModel(phase: .switcher, appearance: .light),
        skipsArrival: true,
        onFinish    : { _ in }
    )
}

#Preview("Onboarding · Welcome (Arrival)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .switcher),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Welcome (Wide)") {
    OnboardingView(
        viewModel   : .makePreviewModel(phase: .switcher),
        skipsArrival: true,
        onFinish    : { _ in }
    )
    .frame(width: 1100, height: 720)
}

#Preview("Onboarding · Detail (Codex, found)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .detail(.codex)),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Detail (Codex, ACP offered, Light, Wide)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .detail(.codex), appearance: .light),
        onFinish : { _ in }
    )
    .frame(width: 1200, height: 800)
}

#Preview("Onboarding · Workspace & Tools (Wide)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .workspace),
        onFinish : { _ in }
    )
    .frame(width: 1100, height: 720)
}

#Preview("Onboarding · Detail (Antigravity CLI)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .detail(.antigravity)),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Detail (OpenRouter)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .detail(.openRouter)),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Detail (CLIProxyAPI)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .detail(.cliProxy)),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Workspace & Tools") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .workspace),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · MCP Servers") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .mcp),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · MCP Servers (Editing)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .mcp, isEditingMCP: true),
        onFinish : { _ in }
    )
    .frame(width: 680, height: 600)
}

#Preview("Onboarding · MCP Servers (Editing, Light, Wide)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .mcp, appearance: .light, isEditingMCP: true),
        onFinish : { _ in }
    )
    .frame(width: 1100, height: 720)
}

#Preview("Onboarding · Appearance & Editor") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .theme),
        onFinish : { _ in }
    )
}

#Preview("Onboarding · Workspace & Tools (Large)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .workspace),
        onFinish : { _ in }
    )
    .frame(width: 1000, height: 900)
}

#Preview("Onboarding · Appearance & Editor (Large)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .theme),
        onFinish : { _ in }
    )
    .frame(width: 1000, height: 900)
}

#Preview("Onboarding · Appearance & Editor (Light)") {
    OnboardingView(
        viewModel: .makePreviewModel(phase: .theme, appearance: .light),
        onFinish : { _ in }
    )
}
#endif
