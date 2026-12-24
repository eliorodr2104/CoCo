#if DEBUG && os(macOS)
import SwiftUI

/// A window like the app's: the sidebar on one side, and a chat with the prototype's own controls on the other.
struct PrototypeShell: View {

    let prototype: SidebarPrototype
    let model    : PrototypeSidebarModel

    var body: some View {
        NavigationSplitView {
            PrototypeSidebarView(model: model, hasFilters: prototype == .filters)
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 220, ideal: 272, max: 360)
        } detail: {
            PrototypeStage(prototype: prototype, model: model)
                .navigationSplitViewColumnWidth(min: 480, ideal: 780)
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .overlay {
            if prototype == .filters {
                PrototypeToolbarLayer(model: model)
            }
        }
        .environment(\.cocoTheme, model.theme)
        .tint(Color(model.theme.accentColorName))
    }
}
#endif
