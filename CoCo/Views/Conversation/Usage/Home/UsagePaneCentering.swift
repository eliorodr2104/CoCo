#if os(macOS)
import SwiftUI

/// Keeps the dashboard in the middle of the pane: at once while the window is dragged, gliding when the pane jumps, as it
/// does under a composer that takes in an image. Only this is worked out again at each size, never the rows.
struct UsagePaneCentering: ViewModifier {

    /// The least change that is a jump. A window being dragged goes in smaller steps.
    private static let jump: CGFloat = 16

    let height: CGFloat

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var paneHeight: CGFloat?

    func body(content: Content) -> some View {
        Color.clear
            .allowsHitTesting(false)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { new in
                let isJump = paneHeight.map { abs(new - $0) >= Self.jump } ?? false
                withAnimation(isJump && !reducesMotion ? UsageRowPresence.movement : nil) {
                    paneHeight = new
                }
            }
            .overlay(alignment: .top) {
                if let paneHeight {
                    content.offset(y: ((paneHeight - height) / 2).rounded())
                }
            }
    }
}
#endif
