#if os(macOS)
import SwiftUI

/// A symbol at the end of the list of projects. All of them stand in one column.
struct ProjectListButton: View {

    let title : String
    let symbol: String
    let help  : String
    let action: () -> Void

    @State
    private var isHovered = false

    private static let side: CGFloat = 24

    var body: some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isHovered ? AnyShapeStyle(.primary) : AnyShapeStyle(SettingsInk.quiet))
            .frame(width: Self.side, height: Self.side)
            .background(Color.primary.opacity(isHovered ? SettingsInk.hover : 0), in: CoCoRadii.shape(CoCoRadii.control))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            // The symbol, and not the room around it, ends where the controls below do.
            .padding(.trailing, SettingsRowMetrics.inset - 6)
            .help(help)
            .accessibilityLabel(title)
    }
}
#endif
