import SwiftUI

/// The branch of a chat that matters, and its node. It starts as the trunk is, a little over the fork, and has its
/// own colour by the time it gets there.
struct SidebarRoot: View {

    /// The stretch of trunk that is part of it, over the fork.
    private static let lead: CGFloat = 9

    let reach: SidebarReach
    /// The trunk's colour.
    let rest : Color
    let color: Color
    let isStill: Bool

    @State
    private var length: CGFloat = 0

    var body: some View {
        let start = SidebarBranch.nodeY - SidebarBranch.rise

        ZStack(alignment: .topLeading) {
            SidebarBranch(
                top   : start - Self.lead,
                y     : SidebarBranch.nodeY,
                endX  : reach.endX,
                length: length * reach.length
            )
            .stroke(
                LinearGradient(
                    stops: [
                        .init(color: rest, location: 0),
                        .init(color: color, location: 1),
                    ],
                    startPoint: .init(x: 0.5, y: (start - Self.lead / 2) / SidebarRow.chatHeight),
                    endPoint  : .init(x: 0.5, y: (SidebarBranch.nodeY - 2) / SidebarRow.chatHeight)
                ),
                style: SidebarBranch.pen
            )

            SidebarNode(reach: reach, color: color)
                .position(x: SidebarBranch.nodeX, y: SidebarBranch.nodeY)
                .id(reach)
                .transition(.opacity)
        }
        .frame(width: SidebarBranch.column, height: SidebarRow.chatHeight, alignment: .topLeading)
        .animation(isStill ? .easeOut(duration: 0.12) : .smooth(duration: 0.3), value: reach)
        .onAppear {
            withAnimation(isStill ? nil : .smooth(duration: 0.34)) { length = 1 }
        }
    }
}
