#if os(macOS)
import SwiftUI

/// What opens a tab of `Details`: any part of the project, or a new terminal. One that is open already is shown.
struct InspectorAddMenu: View {

    let onOpen       : (GitSection) -> Void
    /// Nil offers none.
    let onNewTerminal: (() -> Void)?

    var body: some View {
        Menu {
            // macOS 27 hides the symbol of a menu item unless it is asked for. Set on the items only: on the menu it would
            // put the title beside the plus.
            Group {
                ForEach(GitSection.allCases, id: \.self) { section in
                    Button(section.title, systemImage: Self.symbol(of: section)) { onOpen(section) }
                }
                if let onNewTerminal {
                    Divider()
                    Button("New Terminal", systemImage: "terminal", action: onNewTerminal)
                }
            }
            .labelStyle(.titleAndIcon)
        } label: {
            Label("Open in Details", systemImage: "plus")
        }
        // Any other style has the toolbar draw the label its own way.
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .help("Open the changes, the commits, the worktrees or a terminal")
    }

    nonisolated static func symbol(of section: GitSection) -> String {
        switch section {
        case .changes:   "plus.forwardslash.minus"
        case .commits:   "clock.arrow.trianglehead.counterclockwise.rotate.90"
        case .worktrees: "arrow.triangle.branch"
        }
    }
}
#endif
