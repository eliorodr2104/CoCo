import SwiftUI

extension AgentCommandKind {

    var title: String {
        switch self {
            case .session:  "Session"
            case .skill:    "Skill"
            case .tool:     "MCP tool"
            case .settings: "Settings"
            case .general:  "Command"
        }
    }

    var symbolName: String {
        switch self {
            case .session:  "clock.arrow.circlepath"
            case .skill:    "sparkles"
            case .tool:     "puzzlepiece.extension"
            case .settings: "gearshape"
            case .general:  "terminal"
        }
    }

    /// A little of its hue, dark or light enough to be read on the composer's glass in any theme.
    func color(in colorScheme: ColorScheme) -> Color {
        let hue: Color = switch self {
            case .session:  .teal
            case .skill:    .purple
            case .tool:     .orange
            case .settings: .gray
            case .general:  .blue
        }
        return colorScheme == .dark ? hue.mix(with: .white, by: 0.55) : hue.mix(with: .black, by: 0.45)
    }
}
