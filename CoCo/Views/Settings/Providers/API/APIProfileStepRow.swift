#if os(macOS)
import SwiftUI

/// A part of a server to set up: its number or what became of it, its name with a control, and its fields.
struct APIProfileStepRow<Accessory: View, Content: View>: View {

    let number: Int
    let title : String
    let state : ProviderStep.State
    /// What the search calls it.
    var item  : SettingsItem?

    @ViewBuilder
    var accessory: Accessory

    @ViewBuilder
    var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProviderStepMarker(number: number, state: state)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .accessibilityLabel("Step \(number), \(title)")
                        .accessibilityValue(state.words)
                    Spacer(minLength: 8)
                    accessory
                }
                .frame(minHeight: ProviderStepMarker.side)
                content
            }
        }
        .settingsBlock()
        .settingsLanding(item, cornerRadius: CoCoRadii.control)
        .accessibilityElement(children: .contain)
    }
}
#endif
