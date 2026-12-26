#if os(macOS)
import SwiftUI

/// How a terminal's shell stands, told apart by its shape as well as by its colour.
struct TerminalStatusMark: View {

    let state: TerminalSessionState

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Group {
            switch state {
            case .idle:
                Circle().strokeBorder(.tertiary, lineWidth: 1).frame(width: 6, height: 6)
            case .running:
                Circle().fill(Color.green.legible(in: colorScheme, on: theme)).frame(width: 6, height: 6)
            case .exited(code: 0):
                Image(systemName: "checkmark").foregroundStyle(.secondary)
            case .exited, .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.red.legible(in: colorScheme, on: theme))
            }
        }
        .font(.system(size: 8.5, weight: .bold))
        // As wide whichever it is, so that the name beside it does not move as the shell ends.
        .frame(width: 11)
        .accessibilityHidden(true)
    }

    static func words(for state: TerminalSessionState) -> String {
        switch state {
        case .idle:               "Not started"
        case .running:            "Running"
        case .exited(code: 0):    "Exited"
        case .exited(let code):   "Exited with code \(code)"
        case .failed(let reason): reason
        }
    }
}
#endif
