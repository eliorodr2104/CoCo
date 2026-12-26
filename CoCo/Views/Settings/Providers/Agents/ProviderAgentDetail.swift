#if os(macOS)
import SwiftUI

/// What is under an open agent: the way to a chat with it, its adapter, and how it is started.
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

        // Each thing on a surface of its own, apart from the line above and from the next.
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 18) {
                if !guide.steps.isEmpty {
                    ProviderStepStrip(steps: guide.steps)
                }

                ProviderGuideView(guide: guide, isBusy: isBusy(guide), onAction: perform)

                if let problem = model.problems[provider] {
                    ProviderErrorText(message: problem)
                }
            }
            .providerPanel()

            if let profile = agent.profile {
                if let adapter = agent.adapter {
                    ProviderAdapterBlock(
                        agent    : agent,
                        adapter  : adapter,
                        isBusy   : isInstalling,
                        isOffered: guide.action == .installAdapter || guide.action == .useAdapter,
                        onInstall: { perform(.installAdapter) },
                        onUse    : { perform(.useAdapter) },
                        onLeave  : { Task { await model.reset(provider) } }
                    )
                }

                ProviderLaunchBlock(
                    agent  : agent,
                    profile: profile,
                    onSave : { profile in Task { await model.save(profile) } },
                    onReset: { Task { await model.reset(provider) } }
                )

                if !agent.events.isEmpty {
                    ProviderRecentEvents(events: agent.events)
                        .providerPanel()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: guide)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: agent)
        .confirmationDialog(
            "\(agent.adapterPath == nil ? "Install" : "Update") \(agent.adapter?.displayName ?? "")?",
            isPresented    : $isAsking,
            titleVisibility: .visible,
            presenting     : agent.adapter
        ) { _ in
            Button(agent.adapterPath == nil ? "Install via npm" : "Update via npm") {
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
