#if os(macOS)
import SwiftUI

/// What `Details` start from, how worktrees are made, and, apart, the preferences nothing follows yet (`COCO-014`).
struct GitSettingsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : "Changes",
                footer: "Applies when Details first show a project. On main itself, Uncommitted is shown."
            ) {
                SettingsRow(.detailsComparison) {
                    SettingsSegmented(
                        title    : SettingsItem.detailsComparison.title,
                        values   : AppPreferences.DetailsComparison.allCases,
                        label    : \.title,
                        selection: binding(\.detailsComparison)
                    )
                }
            }

            SettingsSection(
                title : "Worktrees",
                footer: "You can change both each time, as you create one in Details."
            ) {
                fact(.worktreeBase, "The current branch")
                fact(.worktreeFolder, "Beside the project folder")
            }

            SettingsSection(
                title : "Coming Soon",
                footer: "Your choice is saved, and changes nothing until CoCo supports it."
            ) {
                SettingsRow(.diffLayout) {
                    SettingsSegmented(
                        title    : SettingsItem.diffLayout.title,
                        values   : AppPreferences.DiffLayout.allCases,
                        label    : \.title,
                        selection: binding(\.diffLayout)
                    )
                }

                SettingsRow(.worktrees) {
                    Picker(SettingsItem.worktrees.title, selection: binding(\.worktreeStrategy)) {
                        ForEach(AppPreferences.WorktreeStrategy.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(.primary)
                    .fixedSize()
                }
            }
        }
    }

    /// How it is, with nothing to choose.
    private func fact(
        _ item : SettingsItem,
        _ value: String
    ) -> some View {
        SettingsRow(item) {
            Text(value)
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsInk.quiet)
        }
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
