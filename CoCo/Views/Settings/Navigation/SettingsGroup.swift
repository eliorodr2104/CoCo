/// The headers of the settings' sidebar.
nonisolated enum SettingsGroup: String, CaseIterable, Identifiable, Sendable {

    case app
    case code
    case agents
    case info

    var id: String { rawValue }

    var title: String {
        switch self {
        case .app:    "App"
        case .code:   "Code"
        case .agents: "Agents & Safety"
        case .info:   "Info"
        }
    }

    var tabs: [SettingsTab] {
        SettingsTab.allCases.filter { $0.group == self }
    }
}
