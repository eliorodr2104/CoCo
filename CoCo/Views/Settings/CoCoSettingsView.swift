#if os(macOS)
import SwiftUI

/// The Settings window: the panes in a sidebar, and the open one beside it on the theme's ground (`COCO-008`).
struct CoCoSettingsView: View {

    let services: AppServices

    /// Each window keeps the pane it had.
    @SceneStorage("coco.settings.selectedTab")
    private var storedTab = SettingsTab.general.rawValue

    @State
    private var navigation: SettingsNavigation

    init(
        services  : AppServices,
        navigation: SettingsNavigation? = nil
    ) {
        self.services = services
        _navigation   = State(initialValue: navigation ?? SettingsNavigation())
    }

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(navigation: navigation)
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 210, ideal: 232, max: 260)
        } detail: {
            pane(navigation.tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(services.activeTheme.groundColorName).ignoresSafeArea())
                .environment(\.settingsProject, project)
                .environment(\.settingsArrival, navigation.arrival)
                .navigationTitle(navigation.tab.title)
                .navigationSubtitle(navigation.tab.subtitle)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        SettingsScopeMenu(services: services, navigation: navigation)
                            // Its margin is for the window's edge. In Providers the refresh button comes after it.
                            .padding(.trailing, navigation.tab == .providers ? -8 : 0)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        }
        .background { SettingsToolbarStyle() }
        .environment(\.cocoTheme, services.activeTheme)
        .environment(
            \.editorTypography,
            EditorTypography(
                family     : services.activeEditorFontFamily,
                size       : services.activeEditorFontSize,
                lineSpacing: services.activeEditorLineSpacingPts
            )
        )
        .tint(Color(services.activeTheme.accentColorName))
        .frame(
            minWidth   : 820,
            idealWidth : 940,
            minHeight  : 560,
            idealHeight: 700
        )
        .onAppear {
            navigation.select(services.requestedSettingsTab ?? SettingsTab(stored: storedTab))
            services.requestedSettingsTab = nil
        }
        .onChange(of: navigation.tab) {
            storedTab = navigation.tab.rawValue
        }
        .onChange(of: services.requestedSettingsTab) {
            if let requested = services.requestedSettingsTab {
                navigation.select(requested)
                services.requestedSettingsTab = nil
            }
        }
    }

    /// Only where a project can have a value of its own: elsewhere what is changed is this Mac's.
    private var project: SidebarProject? {
        navigation.tab.isScoped ? navigation.project(in: services.knownProjects) : nil
    }

    @ViewBuilder
    private func pane(_ tab: SettingsTab) -> some View {
        switch tab {
        case .general:     GeneralSettingsView(services: services)
        case .appearance:  AppearanceSettingsView(services: services)
        case .shortcuts:   ShortcutsSettingsView(services: services)
        case .voice:       VoiceTranscriptSettingsView(services: services)
        case .projects:    ProjectsSettingsView(services: services)
        case .git:         GitSettingsView(services: services)
        case .providers:   ProviderSettingsView(services: services)
        case .mcpTools:    MCPServersView(services: services)
        case .browser:     BrowserSettingsView(services: services)
        case .permissions: PermissionsDiagnosticsView(services: services)
        case .about:       AboutSettingsView(services: services)
        }
    }
}

#Preview("CoCo Settings · Dark") {
    CoCoSettingsView(services: .makePreviewServices())
        .preferredColorScheme(.dark)
}

#Preview("CoCo Settings · Light") {
    CoCoSettingsView(services: .makePreviewServices())
        .preferredColorScheme(.light)
}
#endif
