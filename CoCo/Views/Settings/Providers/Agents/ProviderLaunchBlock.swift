#if os(macOS)
import SwiftUI

/// The line an agent is started with, and in its place the fields to change it.
struct ProviderLaunchBlock: View {

    let agent  : ProviderAgent
    let profile: ProviderProfile
    let onSave : (ProviderProfile) -> Void
    let onReset: () -> Void

    @State
    private var isEditing = false

    @State
    private var draft: ProviderLaunchDraft

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        agent  : ProviderAgent,
        profile: ProviderProfile,
        onSave : @escaping (ProviderProfile) -> Void,
        onReset: @escaping () -> Void
    ) {
        self.agent   = agent
        self.profile = profile
        self.onSave  = onSave
        self.onReset = onReset
        _draft       = State(initialValue: ProviderLaunchDraft(profile))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Starts with")
                    .font(.system(size: 13, weight: .medium))
                    .accessibilityAddTraits(.isHeader)
                if agent.isCustomized {
                    StatusPill(title: "Custom")
                }
                Spacer(minLength: 8)
                controls
            }

            if isEditing {
                ProviderLaunchFields(draft: $draft)
                    .transition(swap)
            } else {
                facts
                    .transition(swap)
            }
        }
        .providerPanel()
        .onChange(of: profile) { draft = ProviderLaunchDraft(profile) }
    }

    /// The last one is the same button before and after, for its symbol to become the other.
    private var controls: some View {
        let isChanged = draft.isChanged(from: profile)

        return HStack(spacing: 8) {
            if isEditing {
                ProviderIconButton(title: "Reset to Default", symbol: "arrow.counterclockwise", action: onReset)
                    // Out of the adapter there is a button of its own.
                    .disabled(!agent.isCustomized)
                    .transition(.opacity)
                ProviderIconButton(title: "Discard Changes", symbol: "xmark") {
                    draft = ProviderLaunchDraft(profile)
                    setEditing(false)
                }
                .disabled(!isChanged)
                .transition(.opacity)
            }
            ProviderIconButton(
                title : isEditing ? isChanged ? "Save and Finish" : "Done" : "Edit How \(agent.provider.title) Starts",
                symbol: isEditing ? "checkmark" : "pencil",
                look  : isEditing ? .prominent : .standing
            ) {
                if isEditing, isChanged { onSave(draft.applied(to: profile)) }
                setEditing(!isEditing)
            }
            .disabled(isEditing && !draft.hasExecutable)
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProviderDetailRow(title: "Command") {
                Text(agent.commandLine ?? "")
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(agent.commandLine ?? "")
            }
            // Their values can be secrets.
            if !profile.environment.isEmpty {
                ProviderDetailRow(title: "Environment") {
                    Text(profile.environment.keys.sorted().joined(separator: ", "))
                        .font(.system(size: 12, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var swap: AnyTransition {
        reducesMotion ? .identity : AnyTransition(.blurReplace)
    }

    /// In a transaction, as what is under the card has to make room at the same pace.
    private func setEditing(_ isEditing: Bool) {
        withAnimation(reducesMotion ? nil : .smooth(duration: 0.32)) { self.isEditing = isEditing }
    }
}
#endif
