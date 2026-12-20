import SwiftUI

extension SidebarThreadStatus {

    /// Semantic colour of the state mark and its words in sidebar rows.
    func color(in theme: CoCoTheme) -> Color {
        switch self {
            case .idle:
                .secondary
            case .working:
                Color(theme.accentColorName)
            case .finished:
                .green
            case .waiting:
                .orange
            case .error:
                .red
        }
    }

    /// Said in words only where there is something to follow or to do. A thread at rest shows its time alone.
    var caption: String? {
        switch self {
            case .working, .waiting:
                title
            case .error:
                "Failed"
            case .idle, .finished:
                nil
        }
    }
}
