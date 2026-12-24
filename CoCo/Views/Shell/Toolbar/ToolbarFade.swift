#if os(macOS)
import SwiftUI

/// What the chat's rows go under at the window's top: out of focus first, then into the ground, so that none is
/// cut by an edge and the toolbar stays readable.
struct ToolbarFade: View {

    /// How far below the toolbar it begins: no more than the room over the first row.
    private static let reach = TranscriptLayout.verticalInset - 2

    let toolbarHeight: CGFloat

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        // None under a banner, which is between the toolbar and the rows.
        if toolbarHeight > 0 {
            let ground = Color(theme.groundColorName)
            let height = toolbarHeight + Self.reach
            let edge   = toolbarHeight / height

            ZStack {
                if !reducesTransparency {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: edge * 0.6),
                                    .init(color: .clear, location: 0.94),
                                ],
                                startPoint: .top,
                                endPoint  : .bottom
                            )
                        }
                }
                // Strong enough to hide that a material is lighter than a dark ground.
                LinearGradient(
                    stops: [
                        .init(color: ground.opacity(reducesTransparency ? 1 : 0.9), location: 0),
                        .init(color: ground.opacity(reducesTransparency ? 1 : 0.8), location: edge * (reducesTransparency ? 1 : 0.75)),
                        .init(color: ground.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint  : .bottom
                )
            }
            .frame(height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
#endif
