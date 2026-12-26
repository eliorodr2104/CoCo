#if os(macOS)
import SwiftUI

/// Whose settings the pane shows: this Mac's, or those of one project. Where a project can have none of its own it stays
/// on this Mac.
struct SettingsScopeMenu: View {

    let services: AppServices

    @Bindable
    var navigation: SettingsNavigation

    /// One that is gone is this Mac again.
    private var project: SidebarProject? {
        navigation.tab.isScoped ? navigation.project(in: services.knownProjects) : nil
    }

    private var isEnabled: Bool {
        navigation.tab.isScoped && !services.knownProjects.isEmpty
    }

    var body: some View {
        Menu {
            Picker(
                "Settings for",
                selection: Binding(
                    get: { project?.id },
                    set: { navigation.projectID = $0 }
                )
            ) {
                Label("This Mac", systemImage: "desktopcomputer")
                    .tag(UUID?.none)
                Section("Projects") {
                    ForEach(services.knownProjects) { project in
                        Label(project.name, systemImage: services.projectOverrides[project.id] == nil ? "folder" : "folder.fill")
                            .tag(UUID?.some(project.id))
                    }
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: project == nil ? "desktopcomputer" : "folder")
                    .font(.system(size: 11))
                Text(project?.name ?? "This Mac")
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    // A long name does not push the title away.
                    .frame(maxWidth: 130)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: SettingsRowMetrics.toolbarHeight)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Capsule())
            .glassEffect(.regular.interactive(isEnabled), in: .capsule)
        }
        // Any other style has the toolbar draw the label its own way, or not at all.
        .menuStyle(.button)
        .buttonStyle(SteadyButtonStyle())
        .fixedSize()
        // As far from the window's edge as the title is from the sidebar. In Shortcuts its reset button comes after.
        .padding(.trailing, navigation.tab == .shortcuts ? 8 : 16)
        .menuIndicator(.hidden)
        .disabled(!isEnabled)
        .help(navigation.tab.isScoped ? "Whose settings are shown and changed" : "These are the same for every project")
        .accessibilityLabel("Settings for")
        .accessibilityValue(project?.name ?? "This Mac")
    }
}
#endif
