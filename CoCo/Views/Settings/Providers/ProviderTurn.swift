#if os(macOS)
import SwiftUI

/// Has an arrow go round for as long as something is under way. It always ends upright.
struct ProviderTurn: ViewModifier {

    private static let turn = 0.8

    let isBusy: Bool

    @State
    private var turns = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func body(content: Content) -> some View {
        content
            // Only the arrow: `withAnimation` would take along whatever else is laid out with it, and have the whole
            // button slide to its place.
            .animation(.linear(duration: Self.turn)) { $0.rotationEffect(.degrees(Double(turns) * 360)) }
            .task(id: isBusy) {
                while isBusy, !reducesMotion, !Task.isCancelled {
                    turns += 1
                    try? await Task.sleep(for: .seconds(Self.turn))
                }
            }
    }
}
#endif
