#if os(macOS)
import SwiftUI

/// Root macOS Settings window: one `NavigationSplitView` with a grouped sidebar (`COCO-008`).
struct CoCoSettingsView: View {

    enum SettingsTab: String, CaseIterable, Hashable, Identifiable {
        case general
        case appearance
        case shortcuts
        case voice
        case projects
        case git
        case providers
        case mcpTools
        case browser
        case permissions
        case about

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general:     "General"
            case .appearance:  "Appearance"
            case .shortcuts:   "Shortcuts"
            case .voice:       "Voice & Transcript"
            case .projects:    "Projects"
            case .git:         "Git & Worktrees"
            case .providers:   "Providers"
            case .mcpTools:    "Tools & MCP"
            case .browser:     "Browser"
            case .permissions: "Permissions & Diagnostics"
            case .about:       "About"
            }
        }

        var symbolName: String {
            switch self {
            case .general:     "gearshape"
            case .appearance:  "paintpalette"
            case .shortcuts:   "keyboard"
            case .voice:       "mic"
            case .projects:    "folder"
            case .git:         "arrow.triangle.branch"
            case .providers:   "cpu"
            case .mcpTools:    "wrench.and.screwdriver"
            case .browser:     "globe"
            case .permissions: "checkmark.shield"
            case .about:       "info.circle"
            }
        }
    }

    private static let sections: [(title: String, tabs: [SettingsTab])] = [
        ("App",             [.general, .appearance, .shortcuts, .voice]),
        ("Code",            [.projects, .git]),
        ("Agents & Safety", [.providers, .mcpTools, .browser, .permissions]),
        ("Info",            [.about]),
    ]

    let services: AppServices

    @SceneStorage("coco.settings.selectedTab")
    private var selectedTabRawValue: String = SettingsTab.general.rawValue

    private var selectedTab: SettingsTab {
        SettingsTab(rawValue: selectedTabRawValue) ?? .general
    }

    private var selectionBinding: Binding<SettingsTab?> {
        Binding(
            get: { selectedTab },
            set: { newValue in
                if let newValue {
                    selectedTabRawValue = newValue.rawValue
                }
            }
        )
    }

    var body: some View {
        NavigationSplitView {
            List(selection: selectionBinding) {
                ForEach(Self.sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.tabs) { tab in
                            Label(tab.title, systemImage: tab.symbolName)
                                .tag(tab)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .toolbar(removing: .sidebarToggle)
            .frame(minWidth: 196)
            .navigationSplitViewColumnWidth(
                min  : 196,
                ideal: 232,
                max  : 250
            )
        } detail: {
            detailContent
                .frame(
                    maxWidth : .infinity,
                    maxHeight: .infinity
                )
                .scrollContentBackground(.hidden)
                .background(Color(services.activeTheme.groundColorName))
                .navigationTitle(selectedTab.title)
        }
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
            minWidth   : 800,
            idealWidth : 860,
            minHeight  : 540,
            idealHeight: 620
        )
        .onChange(of: services.requestedSettingsTab, initial: true) {
            if let requested = services.requestedSettingsTab {
                selectedTabRawValue = requested.rawValue
                services.requestedSettingsTab = nil
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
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
