#if DEBUG && os(macOS)
import SwiftUI

/// The branch of a chat that matters, and its node. It starts as the trunk is, a little over the fork, and has its
/// own colour by the time it gets there.
struct PrototypeRoot: View {

    /// The stretch of trunk that is part of it, over the fork.
    private static let lead: CGFloat = 9

    let reach: PrototypeReach
    /// The trunk's colour.
    let rest : Color
    let color: Color
    let isStill: Bool

    @State
    private var length: CGFloat = 0

    var body: some View {
        let start = PrototypeBranch.nodeY - PrototypeBranch.rise

        ZStack(alignment: .topLeading) {
            PrototypeBranch(
                top   : start - Self.lead,
                y     : PrototypeBranch.nodeY,
                endX  : reach.endX,
                length: length * reach.length
            )
            .stroke(
                LinearGradient(
                    stops: [
                        .init(color: rest, location: 0),
                        .init(color: color, location: 1),
                    ],
                    startPoint: .init(x: 0.5, y: (start - Self.lead / 2) / PrototypeRow.chatHeight),
                    endPoint  : .init(x: 0.5, y: (PrototypeBranch.nodeY - 2) / PrototypeRow.chatHeight)
                ),
                style: PrototypeBranch.pen
            )

            PrototypeNode(reach: reach, color: color)
                .position(x: PrototypeBranch.nodeX, y: PrototypeBranch.nodeY)
                .id(reach)
                .transition(.opacity)
        }
        .frame(width: PrototypeBranch.column, height: PrototypeRow.chatHeight, alignment: .topLeading)
        .animation(isStill ? .easeOut(duration: 0.12) : .smooth(duration: 0.3), value: reach)
        .onAppear {
            withAnimation(isStill ? nil : .smooth(duration: 0.34)) { length = 1 }
        }
    }
}
#endif
