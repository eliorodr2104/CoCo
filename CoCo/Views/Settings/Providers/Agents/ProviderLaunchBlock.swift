#if os(macOS)
import SwiftUI

/// The line an agent is started with, and the fields to change it.
struct ProviderLaunchBlock: View {

    let agent  : ProviderAgent
    let profile: ProviderProfile
    let model  : ProviderListModel

    @State
    private var isEditing = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProviderDetailRow(title: "Starts with") {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(agent.commandLine ?? "")
                        .font(.system(size: 12, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    if agent.isCustomized {
                        StatusPill(title: "Custom")
                    }
                    Spacer(minLength: 8)
                    Button(isEditing ? "Done" : "Edit") { isEditing.toggle() }
                        .accessibilityLabel(isEditing ? "Done" : "Edit how \(agent.provider.title) starts")
                }
            }

            // Their values can be secrets.
            if !profile.environment.isEmpty {
                ProviderDetailRow(title: "Environment") {
                    Text(profile.environment.keys.sorted().joined(separator: ", "))
                        .font(.system(size: 12, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if isEditing {
                ProviderLaunchProfile(
                    profile: profile,
                    onSave : { profile in Task { await model.save(profile) } },
                    onReset: { Task { await model.reset(agent.provider) } }
                )
                .transition(.opacity)
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: isEditing)
    }
}
#endif
