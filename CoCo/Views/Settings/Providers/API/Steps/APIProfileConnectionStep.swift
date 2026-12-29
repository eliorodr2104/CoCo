#if os(macOS)
import SwiftUI

/// Asks the server for its models, and shows them.
struct APIProfileConnectionStep: View {

    /// What a test says is about one server: another one that stands otherwise has not just been tested.
    private struct Answer: Equatable {

        let kind : APIProfileKind
        let state: CLIProxyConnectionState
    }

    let store: CLIProxyStore
    let state: ProviderStep.State
    let draft: APIProfileDraft

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var configuration: CLIProxyConfiguration { store.configuration }

    var body: some View {
        let models = APIProfileStatus.models(for: store.state, configuration: configuration)

        APIProfileStepRow(number: 3, title: SettingsItem.proxyConnection.title, state: state, item: .proxyConnection) {
            ProviderIconButton(
                title : "Test Connection",
                symbol: "antenna.radiowaves.left.and.right",
                isBusy: store.state == .checking
            ) {
                Task { await store.probe() }
            }
            .disabled(!draft.allowsTest(of: configuration, isBusy: store.isChangingKey))
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                ProviderStatusLine(
                    text  : APIProfileStatus.words(for: store.state, configuration: configuration),
                    badge : APIProfileStatus.badge(for: store.state),
                    note  : configuration.lastTestedAt.map {
                        "Tested \($0.formatted(.dateTime.day().month().hour().minute()))"
                    },
                    output: APIProfileStatus.detail(for: store.state)
                )
                if !models.isEmpty {
                    Text(APIProfileStatus.preview(of: models))
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        // Under the words, past their symbol.
                        .padding(.leading, 27)
                        // Several lines, which are not morphed: those of another server take their place.
                        .id(store.kind)
                        .transition(.providerSwap(reducesMotion: reducesMotion))
                }
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: store.state)
        .onChange(of: Answer(kind: store.kind, state: store.state)) { old, new in
            if old.kind == new.kind, old.state == .checking, new.state != .checking {
                AccessibilityNotification.Announcement(APIProfileStatus.words(for: new.state, configuration: configuration)).post()
            }
        }
    }
}
#endif
