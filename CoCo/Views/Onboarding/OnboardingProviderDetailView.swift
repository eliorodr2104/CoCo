#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Setup screen for one provider: who it is on the left, the timeline of steps on the right.
/// Only the step to do now is open, and the footer's button performs it.
struct OnboardingProviderDetailView: View {

    @Bindable
    var viewModel: OnboardingViewModel

    let provider        : ModelProvider
    let isWide          : Bool
    let iconNamespace   : Namespace.ID
    /// Place of the provider tile in the window, where the ambient light gathers.
    let onPlacement     : (OnboardingPlacement) -> Void
    let onDone          : () -> Void

    @State
    private var isBinaryPickerPresented = false

    @State
    private var isFolderPickerPresented = false

    @State
    private var isEditingEndpoint = false

    @Environment(\.openURL)
    private var openURL

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var setupMode: OnboardingViewModel.SetupMode {
        OnboardingViewModel.setupMode(for: provider)
    }

    var profile: ProviderProfile? {
        viewModel.profiles[provider]
    }

    var discovery: ProviderDiscoveryResult? {
        viewModel.discoveryByProvider[provider]
    }

    private var handshake: OnboardingViewModel.HandshakeState {
        viewModel.handshakeByProvider[provider] ?? .idle
    }

    private var tileState: OnboardingTileState {
        viewModel.tileState(for: provider)
    }

    private var progress: (completed: Int, total: Int) {
        viewModel.stepProgress(for: provider)
    }

    var isACPNextStep: Bool {
        viewModel.isACPNextStep(for: provider)
    }

    private var stepAnimation: Animation {
        reducesMotion
            ? .linear(duration: 0.12)
            : .spring(response: 0.36, dampingFraction: 0.88)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                HStack(
                    alignment: .center,
                    spacing  : isWide ? 56 : 32
                ) {
                    identity
                        .frame(width: isWide ? 280 : 184)
                        // The arriving tile crosses the timeline in front of its text.
                        .zIndex(1)

                    steps
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onboardingColumn()
                .padding(.vertical, 24)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .overlay(alignment: .topLeading) {
                    OnboardingBackButton(
                        help  : "Back to all providers",
                        action: onDone
                    )
                }
                .onboardingColumn()
                // Where the other screens have it, centered on their title.
                .padding(.top, OnboardingLayout.headerTop - 4)
        }
        .animation(stepAnimation, value: progress.completed)
        .animation(stepAnimation, value: isEditingEndpoint)
        .animation(stepAnimation, value: isACPNextStep)
        .animation(stepAnimation, value: viewModel.acpSetup(of: provider))
        .animation(stepAnimation, value: handshake)
        .onChange(of: handshake) { _, new in announce(new) }
        // Here rather than on the step that offers it, which is gone once the agent is on ACP.
        .sheet(isPresented: $viewModel.isACPInstallConfirmPresented) {
            if let adapter = ACPAdapterRecommendation.recommendation(for: provider) {
                ACPAdapterSheet(
                    plan     : ACPAdapterPlan(adapter: adapter),
                    phase    : viewModel.acpSetup(of: provider),
                    onInstall: { Task { await viewModel.installAndSwitchToACPAdapter(for: provider) } },
                    onTest   : { viewModel.verifyConnection(for: provider) }
                )
            }
        }
        .fileImporter(
            isPresented            : $isFolderPickerPresented,
            allowedContentTypes    : [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                viewModel.selectWorkspace(url)
            }
        }
    }

    // MARK: - Identity

    private var identity: some View {
        VStack(spacing: 0) {
            OnboardingTileSurface(
                provider : provider,
                state    : tileState,
                side     : isWide ? 168 : 136,
                iconSide : isWide ? 92 : 74,
                namespace: iconNamespace
            )
            .onGeometryChange(for: OnboardingPlacement.self) { proxy in
                OnboardingPlacement(proxy)
            } action: { placement in
                onPlacement(placement)
            }

            HStack(spacing: 10) {
                Text(provider.title)
                    .font(.title.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)

                if let bridge = profile?.bridge, setupMode == .cli {
                    Rectangle()
                        .fill(Color.primary.opacity(0.22))
                        .frame(width: 1, height: 18)
                        .accessibilityHidden(true)

                    StatusPill(title: bridge == .acp ? "ACP" : "CLI", color: .primary)
                        .help(
                            bridge == .acp
                                ? "Agent Client Protocol: native streaming, permissions, and MCP."
                                : "Local CLI bridge: used until this agent offers a native ACP server."
                        )
                }
            }
            .padding(.top, 20)

            Text(tileState.title)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
                .contentTransition(.opacity)

            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// How chats reach a provider that has no CLI of its own.
    private var note: String? {
        if let profile = viewModel.apiProfile(for: provider) {
            return "Chats run through \(profile.configuration.usedRunner.title)"
        }
        return OnboardingViewModel.answersInChats(provider)
            ? nil
            : "You can prepare it now. CoCo will chat with it once it supports direct APIs."
    }

    // MARK: - Steps

    @ViewBuilder
    private var steps: some View {
        VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            switch setupMode {
            case .cli:
                installStep
                signInStep
                folderStep
            case .api:
                keyStep
                endpointStep(
                    number: 2,
                    title : "API endpoint"
                )
                confirmStep
            case .localServer:
                endpointStep(
                    number: 1,
                    title : "Server endpoint"
                )
                localServerStep
                folderStep
            }
        }
    }

    private var installStep: some View {
        let command = discovery?.status == .missing ? ProviderInstallCommand.command(for: provider) : nil
        let title: String = switch discovery?.status {
        case .ready:        "Installed"
        case .inaccessible: "CLI found, but it can't be run"
        case .missing:      "CLI not found"
        case .unsupported:  "No local CLI configured"
        case nil:           "Looking for the CLI…"
        }

        return step(
            1,
            title : title,
            detail: abbreviated(discovery?.resolvedPath),
            hint  : command == nil
                ? "Install the \(provider.title) CLI and check again, or choose its executable yourself."
                : "Run this, then check again."
        ) {
            if profile != nil {
                HStack(spacing: 4) {
                    if isACPNextStep {
                        OnboardingIconButton(
                            symbol    : "checkmark.shield",
                            help      : "Verify CLI connection instead",
                            isDisabled: discovery?.status != .ready || handshake == .checking
                                || viewModel.acpSetup(of: provider).isInstalling
                        ) {
                            viewModel.verifyConnection(for: provider)
                        }
                    }

                    OnboardingIconButton(
                        symbol: "folder",
                        help  : "Choose executable…"
                    ) {
                        isBinaryPickerPresented = true
                    }
                    .fileImporter(
                        isPresented            : $isBinaryPickerPresented,
                        allowedContentTypes    : [.unixExecutable, .item],
                        allowsMultipleSelection: false
                    ) { result in
                        if case .success(let urls) = result, let url = urls.first {
                            Task {
                                await viewModel.overrideExecutable(url, for: provider)
                            }
                        }
                    }
                }
            }
        } expanded: {
            if let command {
                ProviderCommandBox(command: command, title: "Install") {
                    Task { await viewModel.refreshDiscovery() }
                }
            }
        } accessory: {
            if let adapter = viewModel.offeredACPAdapter(for: provider) {
                acpConnection(adapter)
            }
        }
    }

    private var signInStep: some View {
        let loginCommand = profile?.loginHint
        let agentName: String? = if case .ready(let name) = handshake { name } else { nil }

        return step(
            2,
            title : isCompleted(2) ? "Connection verified" : "Sign in and verify",
            detail: agentName,
            hint  : loginCommand == nil
                ? "Verify that CoCo can talk to this agent."
                : "Not signed in yet? Run this first."
        ) {
            EmptyView()
        } expanded: {
            if let loginCommand {
                ProviderCommandBox(command: loginCommand, title: "Sign in") {
                    // Not before `Connect`, which verifies by itself.
                    if !isACPNextStep { viewModel.verifyConnection(for: provider) }
                }
            }
            handshakeMessage
        } accessory: {
            EmptyView()
        }
    }

    private var folderStep: some View {
        step(
            3,
            title : isCompleted(3) ? "Project folder" : "Choose a project folder",
            detail: abbreviated(viewModel.selectedWorkspaceURL?.path),
            hint  : "You can also do this later, in Workspace & Tools."
        ) {
            if isCompleted(3) {
                OnboardingIconButton(
                    symbol: "folder",
                    help  : "Change folder…"
                ) {
                    isFolderPickerPresented = true
                }
            }
        } expanded: {
            Button("Choose Folder…") {
                isFolderPickerPresented = true
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.primary)
        } accessory: {
            EmptyView()
        }
    }

    private var keyStep: some View {
        let keyBinding = Binding<String>(
            get: { viewModel.apiKeyDrafts[provider] ?? "" },
            set: { viewModel.apiKeyDrafts[provider] = $0 }
        )

        return step(
            1,
            title : isCompleted(1) ? "Key saved in Keychain" : "Add your API key",
            detail: nil,
            hint  : "It is stored only in the macOS Keychain, never in CoCo's files or logs."
        ) {
            if isCompleted(1) {
                OnboardingIconButton(
                    symbol: "trash",
                    help  : "Remove saved API key"
                ) {
                    viewModel.removeAPIKey(for: provider)
                }
            } else if let portalURL = OnboardingViewModel.apiKeyPortalURL(for: provider) {
                OnboardingIconButton(
                    symbol: "arrow.up.right.square",
                    help  : "Open the \(provider.title) key page"
                ) {
                    openURL(portalURL)
                }
            }
        } expanded: {
            CoCoAPIKeyField(
                title               : "API key",
                placeholder         : "Paste your \(provider.title) key",
                key                 : keyBinding,
                isSaved             : isCompleted(1),
                error               : failureMessage,
                showsKeychainCaption: false
            )
            .id(provider)
        } accessory: {
            EmptyView()
        }
    }

    private func endpointStep(
        number: Int,
        title : String
    ) -> some View {
        let defaultEndpoint = OnboardingViewModel.defaultEndpoint(for: provider)
        let endpoint        = viewModel.endpoint(for: provider)
        let binding         = Binding<String>(
            get: { viewModel.endpoint(for: provider) },
            set: { viewModel.setEndpoint($0, for: provider) }
        )

        return step(
            number,
            title : title,
            detail: OnboardingViewModel.endpointURL(endpoint)?.host(),
            hint  : nil
        ) {
            if isEditingEndpoint, endpoint != defaultEndpoint {
                OnboardingIconButton(
                    symbol: "arrow.counterclockwise",
                    help  : "Reset to the default endpoint"
                ) {
                    viewModel.setEndpoint(defaultEndpoint, for: provider)
                }
            }
            OnboardingIconButton(
                symbol: isEditingEndpoint ? "chevron.up" : "slider.horizontal.3",
                help  : isEditingEndpoint ? "Hide endpoint" : "Use a custom endpoint"
            ) {
                isEditingEndpoint.toggle()
            }
        } expanded: {
            EmptyView()
        } accessory: {
            // Stays in place while typing makes the endpoint briefly invalid, keeping focus.
            if isEditingEndpoint || !viewModel.hasValidEndpoint(for: provider) {
                OnboardingField(
                    title      : "Endpoint",
                    placeholder: defaultEndpoint,
                    text       : binding,
                    error      : viewModel.endpointProblem(for: provider)
                )
            }
        }
    }

    private var confirmStep: some View {
        let info: String? = if case .ready(let text) = handshake { text } else { nil }

        return step(
            3,
            title : isCompleted(3) ? "Set up" : "Confirm setup",
            detail: info,
            hint  : viewModel.apiProfile(for: provider) == nil
                ? "Checks that a key is saved and the endpoint is well formed. No request is sent to \(provider.title)."
                : "Asks \(provider.title) only for its list of models."
        ) {
            EmptyView()
        } expanded: {
            handshakeMessage
        } accessory: {
            EmptyView()
        }
    }

    private var localServerStep: some View {
        let info: String? = if case .ready(let text) = handshake { text } else { nil }
        let hasKey        = viewModel.hasSavedKey(for: provider)
        let takesKey      = provider != .ollama
        let keyBinding    = Binding<String>(
            get: { viewModel.apiKeyDrafts[provider] ?? "" },
            set: { viewModel.apiKeyDrafts[provider] = $0 }
        )

        return step(
            2,
            title : isCompleted(2) ? "Server reachable" : "Check the local server",
            detail: info,
            hint  : "Start \(provider.title) on this Mac, then verify."
        ) {
            if hasKey {
                OnboardingIconButton(
                    symbol: "trash",
                    help  : "Remove saved API key"
                ) {
                    viewModel.removeAPIKey(for: provider)
                }
            }
        } expanded: {
            if hasKey {
                Label("Key saved in Keychain, only for this server", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if takesKey {
                CoCoAPIKeyField(
                    title      : "API key (optional)",
                    placeholder: "Paste your \(provider.title) key",
                    key        : keyBinding
                )
            }
            handshakeMessage
        } accessory: {
            EmptyView()
        }
    }

    private var failureMessage: String? {
        if case .failed(let message) = handshake { message } else { nil }
    }

    /// The check under way or the last one's problem, next to the step that ran it.
    @ViewBuilder
    private var handshakeMessage: some View {
        switch handshake {
        case .checking:
            ProviderStatusLine(text: "Verifying connection…", badge: .checking)
        case .needsLogin(let message):
            ProviderStatusLine(
                text : setupMode == .cli && profile?.loginHint != nil ? "Sign in with the command above, then verify" : message,
                badge: .signInRequired
            )
        case .failed(let message):
            ProviderStatusLine(failure: ProviderFailure(message))
        case .idle, .ready:
            EmptyView()
        }
    }

    private func announce(_ state: OnboardingViewModel.HandshakeState) {
        let words: String? = switch state {
        case .idle:                 nil
        case .checking:             "Verifying connection"
        case .ready:                "Connection verified"
        case .needsLogin:           setupMode == .cli ? "Sign-in required" : "API key required"
        case .failed(let message):  "Couldn’t connect. \(ProviderFailure(message).line)"
        }
        guard let words else { return }

        AccessibilityNotification.Announcement("\(provider.title), \(words)").post()
    }

    private func isCompleted(_ number: Int) -> Bool {
        number <= progress.completed
    }

    /// A completed step is one row, the active one is open, and a later one is only its title.
    /// `accessory` belongs to the step itself, so it stays while the step completes.
    private func step<Trailing: View, Expanded: View, Accessory: View>(
        _ number              : Int,
        title                 : String,
        detail                : String?,
        hint                  : String?,
        @ViewBuilder trailing : () -> Trailing,
        @ViewBuilder expanded : () -> Expanded,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        let completed = isCompleted(number)
        let isActive  = number == progress.completed + 1

        return OnboardingTimelineStep(
            number           : number,
            isCompleted      : completed,
            isActive         : isActive,
            showsConnector   : number < progress.total,
            isConnectorFilled: completed,
            isVerified       : tileState == .verified,
            bottomSpacing    : 24
        ) {
            VStack(
                alignment: .leading,
                spacing  : 10
            ) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(isActive ? .headline : .callout.weight(.medium))
                        .foregroundStyle(completed || isActive ? Color.primary : Color.secondary)
                        .fixedSize()

                    if completed, let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(detail)
                    }

                    Spacer(minLength: 8)

                    if completed || isActive {
                        trailing()
                    }
                }
                // Matches the timeline node, so titles center on their number.
                .frame(height: 22)

                if isActive {
                    if let hint {
                        Text(hint)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    expanded()
                }

                if completed || isActive {
                    accessory()
                }
            }
        }
    }

    // MARK: - Helpers

    private func abbreviated(_ path: String?) -> String? {
        path.map { ($0 as NSString).abbreviatingWithTildeInPath }
    }
}
#endif
