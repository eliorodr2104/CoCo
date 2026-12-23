#if os(macOS)
import SwiftUI

/// ComposerTabSlide uncovers a strip (`ComposerTab`) as the composer's shoulder rises for it and keeps it mounted
/// while it sinks back. It moves the strips above it, `above`, as much.
///
/// The layout goes to where it ends at once, so the window and the chat are laid out once, not at every frame. What
/// is animated is only drawn: `rise`, which the glass follows too (`ComposerBodyShape.rise`).
struct ComposerTabSlide<Value: Equatable, Strip: View, Above: View>: View {

    let value: Value?

    /// How much of the strip stands over what is below it.
    @Binding
    var rise: CGFloat

    @ViewBuilder
    let content: (Value) -> Strip

    @ViewBuilder
    let above: () -> Above

    @State
    private var displayed: Value?

    /// The strip's own height, once it is laid out.
    @State
    private var height: CGFloat = 0

    /// Whether the next height is the one the strip rises to, and not one it changed to by itself.
    @State
    private var isArriving = false

    @State
    private var animationID = 0

    /// The room the strip has in the layout.
    private var room: CGFloat {
        value == nil ? 0 : height
    }

    var body: some View {
        VStack(spacing: 0) {
            above()
                .offset(y: room)
                .offset(y: -rise)

            if let displayed {
                content(displayed)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { new in
                        height = new
                        if value != nil { raise(isAnimated: isArriving) }
                    }
                    .opacity(rise > 0 ? 1 : 0)
                    // Never over the box, which it comes out of.
                    .clipShape(Uncovered(height: rise))
                    .offset(y: room)
                    .offset(y: -rise)
                    .frame(height: value == nil ? 0 : nil, alignment: .top)
            }
        }
        .onAppear {
            displayed = value
        }
        .onChange(of: value) {
            if let value {
                isArriving = displayed == nil
                displayed  = value
                // Caught while it was going, its height is known.
                if height > 0, rise < height { raise(isAnimated: true) }
            } else if displayed != nil {
                sink()
            }
        }
    }

    private func raise(isAnimated: Bool) {
        animationID += 1
        isArriving   = false
        withAnimation(isAnimated && !MotionPreferences.reducesMotion ? ComposerBar.stripAnimation : nil) {
            rise = height
        }
    }

    private func sink() {
        animationID += 1
        let id = animationID
        guard !MotionPreferences.reducesMotion else {
            rise      = 0
            height    = 0
            displayed = nil
            return
        }
        withAnimation(ComposerBar.stripAnimation, completionCriteria: .logicallyComplete) {
            rise = 0
        } completion: {
            guard animationID == id, value == nil else { return }

            height    = 0
            displayed = nil
        }
    }

    /// The top `height` points of a view.
    private nonisolated struct Uncovered: Shape {

        var height: CGFloat

        var animatableData: CGFloat {
            get { height }
            set { height = newValue }
        }

        func path(in rect: CGRect) -> Path {
            Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(height, 0)))
        }
    }
}
#endif
