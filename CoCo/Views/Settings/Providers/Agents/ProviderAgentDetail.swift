#if os(macOS)
import SwiftUI

/// What hangs from an open agent: the way to a chat with it, and how it is started.
struct ProviderAgentDetail: View {

    let agent  : ProviderAgent
    let model  : ProviderListModel
    let onSetUp: () -> Void

    @State
    private var isAsking = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var provider: ModelProvider { agent.provider }

    private var isInstalling: Bool { model.installing.contains(provider) }

    var body: some View {
        let guide = ProviderGuide(agent: agent, test: model.tests[provider])

        VStack(alignment: .leading, spacing: 14) {
            if !guide.steps.isEmpty {
                ProviderStepStrip(steps: guide.steps)
            }

            ProviderGuideView(guide: guide, isBusy: isBusy(guide), onAction: perform)

            if let problem = model.problems[provider] {
                ProviderErrorText(message: problem)
            }

            if let profile = agent.profile {
                Rectangle()
                    .fill(Color.primary.opacity(SettingsInk.hairline))
                    .frame(height: 1)

                ProviderLaunchBlock(agent: agent, profile: profile, model: model)

                if let adapter = agent.adapter {
                    ProviderAdapterBlock(
                        adapter    : adapter,
                        isUsingACP : agent.isUsingAdapter,
                        isInstalled: agent.adapterPath != nil,
                        isBusy     : isInstalling,
                        isOffered  : guide.action == .installAdapter || guide.action == .useAdapter,
                        onInstall  : { perform(.installAdapter) },
                        onUse      : { perform(.useAdapter) },
                        onLeave    : { Task { await model.reset(provider) } }
                    )
                }

                if !agent.events.isEmpty {
                    ProviderRecentEvents(events: agent.events)
                }
            }
        }
        .padding(.leading, ProviderAgentHeader.column)
        .padding(.trailing, SettingsRowMetrics.inset)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: guide)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: agent)
        .confirmationDialog(
            "Install \(agent.adapter?.displayName ?? "")?",
            isPresented    : $isAsking,
            titleVisibility: .visible,
            presenting     : agent.adapter
        ) { _ in
            Button("Install via npm") {
                Task { await model.installAdapter(of: provider) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { adapter in
            Text("CoCo will run:\n\(adapter.installCommand)")
        }
    }

    private func isBusy(_ guide: ProviderGuide) -> Bool {
        switch guide.action {
        case .test:           guide.badge == .checking
        case .refresh:        model.list.phase == .refreshing
        case .installAdapter: isInstalling
        case .setUp, .useAdapter: false
        }
    }

    private func perform(_ action: ProviderGuide.Action) {
        switch action {
        case .setUp:          onSetUp()
        case .refresh:        Task { await model.refresh() }
        case .test:           Task { await model.test(provider) }
        case .installAdapter: isAsking = true
        case .useAdapter:     Task { await model.useAdapter(of: provider) }
        }
    }
}
#endif
