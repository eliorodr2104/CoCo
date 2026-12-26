#if os(macOS)
import SwiftUI

extension TerminalSessionState {

    var title: String {
        switch self {
        case .idle:             "Starting"
        case .running:          "Running"
        case .exited(let code): "Exited \(code)"
        case .failed:           "Failed"
        }
    }

    var color: Color {
        switch self {
        case .idle, .exited(code: 0): .secondary
        case .running:                .green
        case .exited, .failed:        .red
        }
    }
}
#endif
