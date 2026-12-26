#if os(macOS)
import SwiftUI

/// The tools of the Settings window, for every pane in one item of its toolbar. The pane's own button has its place kept
/// beside the menu and shows there: AppKit has an item that is added come in from outside the window.
struct SettingsToolbarRow: View {

    let services  : AppServices
    let navigation: SettingsNavigation
    /// The open Providers' own; nil until they were opened.
    let providers : ProviderListModel?

    @Binding
    var isAskingToReset: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                only(in: .providers) {
                    ProviderRefreshButton(isBusy: navigation.tab == .providers && providers?.list.phase != .ready) {
                        services.authWatcher.note(.refreshed)
                        Task { await providers?.refresh() }
                    }
                }
                only(in: .shortcuts) {
                    ShortcutsResetButton(isEnabled: services.shortcuts != ShortcutBindingsStore.defaults) {
                        isAskingToReset = true
                    }
                }
            }

            SettingsScopeMenu(services: services, navigation: navigation)
        }
        // As far from the window's edge as from its top.
        .padding(.trailing, 4)
    }

    /// Always there and only seen in its pane. Nothing but its opacity is animated: with its place, it would slide.
    private func only(
        in tab             : SettingsTab,
        @ViewBuilder button: () -> some View
    ) -> some View {
        let isShown = navigation.tab == tab
        return button()
            .animation(reducesMotion ? nil : .easeOut(duration: 0.18)) { $0.opacity(isShown ? 1 : 0) }
            .allowsHitTesting(isShown)
            .disabled(!isShown)
            .accessibilityHidden(!isShown)
    }
}
#endif
