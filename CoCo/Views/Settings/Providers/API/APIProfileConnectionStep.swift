#if os(macOS)
import SwiftUI

/// Asks the server for its models, and shows them.
struct APIProfileConnectionStep: View {

    let store: CLIProxyStore
    let state: ProviderStep.State
    let draft: APIProfileDraft

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        let models = APIProfileStatus.models(for: store.state, configuration: configuration)

        APIProfileStepRow(number: 3, title: SettingsItem.proxyConnection.title, state: state, item: .proxyConnection) {
            if let lastTestedAt = configuration.lastTestedAt {
                Text("Tested \(lastTestedAt, format: .dateTime.day().month().hour().minute())")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
            }
            ProviderActionButton(title: "Test Connection", isBusy: store.state == .checking) {
                Task { await store.probe() }
            }
            .disabled(!draft.allowsTest(of: configuration, isBusy: store.isChangingKey))
        } content: {
            VStack(alignment: .leading, spacing: 5) {
                if case .failed(let message) = store.state {
                    ProviderErrorText(message: message)
                } else {
                    Text(APIProfileStatus.words(for: store.state, configuration: configuration))
                        .font(.system(size: 12))
                        .foregroundStyle(state == .done ? .primary : SettingsInk.quiet)
                        .contentTransition(.opacity)
                }
                if !models.isEmpty {
                    Text(APIProfileStatus.preview(of: models))
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: store.state)
        .onChange(of: store.state) { old, new in
            if old == .checking, new != .checking {
                AccessibilityNotification.Announcement(APIProfileStatus.words(for: new, configuration: configuration)).post()
            }
        }
    }
}
#endif
