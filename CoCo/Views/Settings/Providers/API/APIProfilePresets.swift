#if os(macOS)
import SwiftUI

/// The servers there can be, side by side, with how each one stands. The chosen one is set up below.
struct APIProfilePresets: View {

    let stores: [CLIProxyStore]

    @Binding
    var selection: APIProfileKind

    @Namespace
    private var frame

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 10) {
            ForEach(stores, id: \.kind) { store in
                APIProfileChip(store: store, isSelected: store.kind == selection, frame: frame) {
                    selection = store.kind
                }
            }
        }
        .animation(reducesMotion ? nil : .spring(duration: 0.32, bounce: 0.12), value: selection)
        .padding(.vertical, 4)
        .settingsBlock()
        .contentShape(.focusEffect, CoCoRadii.shape(CoCoRadii.codeBox))
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            let kinds = stores.map(\.kind)
            switch direction {
            case .left:  selection = SettingsSegmented.neighbour(of: selection, in: kinds, by: -1)
            case .right: selection = SettingsSegmented.neighbour(of: selection, in: kinds, by: 1)
            default:     break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("API profile")
    }
}
#endif
