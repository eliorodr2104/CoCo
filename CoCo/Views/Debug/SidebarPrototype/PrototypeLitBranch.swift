#if DEBUG && os(macOS)
import SwiftUI

/// The way to the chat under the pointer, lit from its project on: down the trunk, through the fork, into the node.
/// It covers what is under it, line for line, and slides along the trunk with the pointer.
struct PrototypeLitBranch: View {

    let top    : CGFloat
    let y      : CGFloat
    let reach  : PrototypeReach
    let color  : Color
    let isStill: Bool

    @State
    private var share: CGFloat = 0

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        PrototypeBranch(top: top, y: y, endX: reach.endX, length: reach.length)
            .trim(from: 0, to: isStill ? 1 : share)
            .stroke(color, style: PrototypeBranch.pen)
            .shadow(color: color.opacity(colorScheme == .dark ? 0.55 : 0.22), radius: 3)
            .animation(isStill ? nil : .smooth(duration: 0.22), value: y)
            .animation(isStill ? nil : .smooth(duration: 0.22), value: reach)
            .onAppear {
                withAnimation(.easeOut(duration: 0.26)) { share = 1 }
            }
    }
}
#endif
