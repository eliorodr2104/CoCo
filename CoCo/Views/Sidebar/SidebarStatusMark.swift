import SwiftUI

/// The state of a thread in the sidebar's rail: nothing at rest, a quiet check for an answer that was not read
/// yet, and a dot or a sign for what is moving or wants attention.
struct SidebarStatusMark: View {

    let status  : SidebarThreadStatus
    let isUnread: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    /// Under a chat at rest, or done, only the answer is left to say.
    private var shown: SidebarThreadStatus {
        switch status {
            case .idle, .finished:
                isUnread ? .finished : .idle
            case .working, .waiting, .error:
                status
        }
    }

    var body: some View {
        let color = shown.color(in: theme).legible(in: colorScheme, on: theme)

        Group {
            switch shown {
                case .idle:
                    // Not an empty view, which would give up its place in the rail.
                    Color.clear
                case .working:
                    #if os(macOS)
                    PulsingSymbolIcon(
                        systemName: "circle.fill",
                        pointSize : 7,
                        tintColor : color
                    )
                    #else
                    dot(color)
                    #endif
                case .waiting:
                    dot(color)
                        .padding(3)
                        .background(color.opacity(0.22), in: Circle())
                case .finished:
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(color)
                case .error:
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(color)
            }
        }
        .frame(width: SidebarMetrics.rail, height: SidebarMetrics.rail)
        .accessibilityHidden(true)
    }

    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }
}
