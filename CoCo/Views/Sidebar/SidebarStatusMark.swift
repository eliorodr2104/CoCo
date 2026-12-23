import SwiftUI

/// The state of a thread in the sidebar's rail: nothing at rest, a quiet check once done, and a dot
/// or a sign for what is moving or wants attention.
struct SidebarStatusMark: View {

    let status: SidebarThreadStatus

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        let color = status.color(in: theme)

        Group {
            switch status {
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
