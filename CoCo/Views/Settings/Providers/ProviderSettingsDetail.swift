#if os(macOS)
import AppKit
import SwiftUI

/// What hangs from an open provider: the next thing to do, and under `Advanced` how it is found and started.
struct ProviderSettingsDetail: View {

    let services    : AppServices
    let result      : ProviderDiscoveryResult
    let availability: ProviderAvailability
    let guide       : ProviderGuide
    let profile     : ProviderProfile?
    let adapterPath : String?
    let isScanning  : Bool
    /// Reads everything again.
    let onChange    : () async -> Void

    @State
    private var showsAdvanced = false

    @State
    private var isAsking = false

    @State
    private var isInstalling = false

    @State
    private var hasCopied = false

    @State
    private var errorMessage: String?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var recommendation: ACPAdapterRecommendation? {
        ACPAdapterRecommendation.recommendation(for: result.provider)
    }

    private var progress: String? {
        if isInstalling { return "Installing with npm…" }

        return isScanning && guide.action == .scanAgain ? "Checking…" : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProviderGuideView(
                guide       : guide,
                availability: availability,
                progress    : progress,
                hasCopied   : hasCopied,
                onAction    : perform
            )

            if let errorMessage {
                ProviderErrorText(message: errorMessage)
            }

            ProviderModelsSection(
                provider: result.provider,
                services: services,
                onRefresh: result.bridge == .codexCLI && result.status == .ready
                    ? { _ = await services.discoverModels(for: result.provider) }
                    : nil
            )

            if profile != nil || recommendation != nil {
                Button {
                    showsAdvanced.toggle()
                } label: {
                    HStack(spacing: 5) {
                        SettingsChevron(isOpen: showsAdvanced)
                        Text("Advanced")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(SettingsInk.quiet)
                    .frame(height: 20)
                    // The arrow is narrower than its place.
                    .padding(.leading, -3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SteadyButtonStyle())
                .accessibilityValue(showsAdvanced ? "Expanded" : "Collapsed")

                if showsAdvanced {
                    advanced
                        .transition(.opacity)
                }
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: showsAdvanced)
        .padding(.leading, ProviderSettingsRow.column)
        .padding(.trailing, SettingsRowMetrics.inset)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog(
            "Install \(recommendation?.displayName ?? "")?",
            isPresented    : $isAsking,
            titleVisibility: .visible,
            presenting     : recommendation
        ) { recommendation in
            Button("Install via npm") {
                Task { await install(recommendation) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { recommendation in
            Text("CoCo will run:\n\(recommendation.installCommand)")
        }
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 18) {
            if result.bridge != nil {
                block("Resolved path") {
                    Text(result.resolvedPath ?? "Not found")
                        .font(.system(size: 12, design: result.resolvedPath == nil ? .default : .monospaced))
                        .foregroundStyle(SettingsInk.quiet)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let loginHint = result.loginHint {
                block("Sign-in command") {
                    ProviderCommandBox(command: loginHint)
                }
            }

            if let recommendation {
                block("ACP adapter") {
                    ProviderAdapterBlock(
                        recommendation: recommendation,
                        isUsingACP    : profile?.bridge == .acp,
                        isInstalled   : adapterPath != nil,
                        isBusy        : isInstalling,
                        isOffered     : guide.action == .installAdapter || guide.action == .useAdapter,
                        onInstall     : { perform(.installAdapter) },
                        onUse         : { perform(.useAdapter) },
                        onLeave       : leaveAdapter
                    )
                }
            }

            if let profile {
                block("Launch profile") {
                    ProviderLaunchProfile(services: services, profile: profile, onChange: onChange)
                }
            }
        }
        .padding(.top, 4)
    }

    private func block<Content: View>(
        _ title             : String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    // MARK: What the buttons do

    private func perform(_ action: ProviderGuide.Action) {
        errorMessage = nil
        switch action {
        case .setUp:
            services.isOnboardingPresented = true
        case .scanAgain:
            Task { await onChange() }
        case .installAdapter:
            isAsking = true
        case .useAdapter:
            guard let recommendation else { return }

            Task { await use(recommendation) }
        case .copySignIn(let command):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            Task {
                hasCopied = true
                try? await Task.sleep(for: .seconds(1.5))
                hasCopied = false
            }
        }
    }

    private func use(_ recommendation: ACPAdapterRecommendation) async {
        // Only a profile with no executable is refused, and this one has it.
        try? await services.acpRegistry.setProfile(recommendation.makeACPProfile())
        await onChange()
    }

    private func leaveAdapter() {
        errorMessage = nil
        Task {
            await services.acpRegistry.resetProfile(for: result.provider)
            await onChange()
        }
    }

    private func install(_ recommendation: ACPAdapterRecommendation) async {
        isInstalling = true
        defer { isInstalling = false }

        do {
            _ = try await ACPAdapterInstaller.install(recommendation)
            await use(recommendation)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
#endif
