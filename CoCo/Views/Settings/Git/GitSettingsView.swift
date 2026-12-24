#if os(macOS)
import SwiftUI

/// Saved preferences for the Git features that are still to come with `COCO-014`.
struct GitSettingsView: View {

    let services: AppServices

    var body: some View {
        Form {
            Section {
                Label("Changes, commits and worktrees are in a chat’s Details. CoCo does not follow these preferences yet: they are saved for when it does.", systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                HStack {
                    Text("Source Control")
                    StatusPill(title: "Changes in Details")
                }
            }

            Section("Diffs") {
                Picker("Default layout", selection: binding(\.diffLayout)) {
                    ForEach(AppPreferences.DiffLayout.allCases) { layout in
                        Text(layout.title).tag(layout)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker("Parallel tasks use", selection: binding(\.worktreeStrategy)) {
                    ForEach(AppPreferences.WorktreeStrategy.allCases) { strategy in
                        Text(strategy.title).tag(strategy)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Worktrees")
            } footer: {
                Text("Today every chat works directly in its project folder.")
            }
        }
        .formStyle(.grouped)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<AppPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { services.appPreferences[keyPath: keyPath] },
            set: { newValue in
                var updated = services.appPreferences
                updated[keyPath: keyPath] = newValue
                services.saveAppPreferences(updated)
            }
        )
    }
}

#Preview("Git Settings · Dark") {
    GitSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 420)
        .preferredColorScheme(.dark)
}
#endif
