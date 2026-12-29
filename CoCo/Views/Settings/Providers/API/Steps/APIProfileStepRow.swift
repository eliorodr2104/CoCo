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
        HStack(alignment: .top, spacing: 14) {
            ProviderStepMarker(number: number, state: state)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .accessibilityLabel("Step \(number), \(title)")
                        .accessibilityValue(state.words)
                    Spacer(minLength: 8)
                    accessory
                }
                .frame(height: ProviderStepMarker.side)
                content
            }
        }
        .padding(.vertical, 8)
        .settingsBlock()
        // What is on its way out does not reach into the next row.
        .clipped()
        // It moves as one: parts of it with an animation of their own would lag behind the rest.
        .geometryGroup()
        .settingsLanding(item, cornerRadius: CoCoRadii.control)
        .accessibilityElement(children: .contain)
    }
}
#endif
