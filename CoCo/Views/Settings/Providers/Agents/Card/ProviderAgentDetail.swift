#if os(macOS)
import SwiftUI

/// What is under an open agent: the way to a chat with it, its adapter, and how it is started.
struct ProviderAgentDetail: View {

    let agent  : ProviderAgent
    let model  : ProviderListModel
    let onSetUp: () -> Void

    /// What npm would be asked for, while the person looks at it.
    @State
    private var plan: ACPAdapterPlan?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var provider: ModelProvider { agent.provider }

    private var isInstalling: Bool { model.setup(of: provider).isInstalling }

    var body: some View {
        let guide = ProviderGuide(agent: agent, test: model.tests[provider], testedAt: model.testedAt[provider])
        let setup = model.setup(of: provider)

        // Each thing on a surface of its own, apart from the line above and from the next.
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 18) {
                if !guide.steps.isEmpty {
                    ProviderStepStrip(steps: guide.steps)
                }

                if setup.isInstalling, let adapter = agent.adapter {
                    let plan = ACPAdapterPlan(adapter: adapter, update: model.update(for: agent))
                    ProviderStatusLine(text: setup.title(for: plan), badge: setup.badge)
                        .transition(.opacity)
                } else {
                    ProviderGuideView(guide: guide, isBusy: isBusy(guide), onAction: perform)
                        .transition(.opacity)
                }

                if let problem = model.problems[provider] {
                    ProviderStatusLine(failure: ProviderFailure(problem))
                }
            }
            // What came of a test is told by the whole panel.
            .providerPanel(tint: model.tests[provider] == nil ? nil : guide.badge.color)

            if let profile = agent.profile {
                if let adapter = agent.adapter {
                    ProviderAdapterBlock(
                        agent    : agent,
                        adapter  : adapter,
                        update   : model.update(for: agent),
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
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: setup)
        .onChange(of: guide) { old, new in
            // What came of a test is told by the card. This is for the rest: that it began, or that how the agent is
            // started was changed.
            guard old.next != new.next, old.badge != .checking else { return }

            AccessibilityNotification.Announcement("\(provider.title), \(new.next)").post()
        }
        .sheet(item: $plan) { plan in
            ACPAdapterSheet(
                plan     : plan,
                phase    : setup,
                onInstall: { Task { await model.installAdapter(of: provider, version: plan.update) } },
                onTest   : { Task { await model.test(provider) } }
            )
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
        case .installAdapter: plan = model.planInstall(of: agent)
        case .useAdapter:     Task { await model.useAdapter(of: provider) }
        }
    }
}
#endif
