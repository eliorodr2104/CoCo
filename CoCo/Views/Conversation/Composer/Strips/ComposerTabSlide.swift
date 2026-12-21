#if os(macOS)
import SwiftUI

/// ComposerTabSlide keeps a composer subcard (`ComposerTab`) mounted while it slides up out from
/// behind the composer box's top edge and slides back down behind it on dismissal.
///
/// SwiftUI drops a removed view's layout height immediately during `.transition` removal inside a
/// `VStack`, so retaining the last displayed value until `progress` returns to `0` ensures both
/// opening and closing animate smoothly in sync with the clip mask and tuck overlap.
struct ComposerTabSlide<Value: Equatable, Strip: View>: View {

    let value  : Value?

    @ViewBuilder
    let content: (Value) -> Strip

    @State
    private var displayed: Value?

    @State
    private var progress: CGFloat = 0

    @State
    private var animationID: Int = 0

    var body: some View {
        Group {
            if let displayed {
                content(displayed)
                    .modifier(SlideModifier(progress: progress))
            }
        }
        .onAppear {
            if let value {
                displayed = value
                progress  = 1
            }
        }
        .onChange(of: value) {
            if let value {
                animationID += 1
                let wasHidden = displayed == nil
                displayed = value
                guard !MotionPreferences.reducesMotion else {
                    progress = 1
                    return
                }
                if wasHidden {
                    progress = 0
                }
                withAnimation(ComposerBar.stripAnimation) {
                    progress = 1
                }
            } else {
                guard displayed != nil else { return }
                animationID += 1
                let token = animationID
                guard !MotionPreferences.reducesMotion else {
                    progress  = 0
                    displayed = nil
                    return
                }
                withAnimation(
                    ComposerBar.stripAnimation,
                    completionCriteria: .logicallyComplete
                ) {
                    progress = 0
                } completion: {
                    guard animationID == token, value == nil else { return }

                    displayed = nil
                }
            }
        }
    }

    private struct SlideModifier: ViewModifier, Animatable {

        var progress: CGFloat

        nonisolated var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func body(content: Content) -> some View {
            let clamped = min(max(progress, 0), 1)
            let opacity = Double(min(max(clamped * 1.8, 0), 1))

            RevealLayout(progress: clamped) {
                content
                    .opacity(opacity)
            }
            // Clip outside RevealLayout so the mask tracks the animated height rather than the
            // subcard's full natural height, preventing bleed through the translucent glass box.
            .clipShape(BottomClip(bottomExtension: ComposerTab.tuck * clamped))
        }
    }

    private nonisolated struct RevealLayout: Layout {

        let progress: CGFloat

        func sizeThatFits(
            proposal: ProposedViewSize,
            subviews: Subviews,
            cache   : inout ()
        ) -> CGSize {
            guard let subview = subviews.first else { return .zero }

            let natural = subview.sizeThatFits(proposal)
            return CGSize(
                width : natural.width,
                height: max(0, natural.height * progress)
            )
        }

        func placeSubviews(
            in bounds: CGRect,
            proposal : ProposedViewSize,
            subviews : Subviews,
            cache    : inout ()
        ) {
            guard let subview = subviews.first else { return }

            let natural = subview.sizeThatFits(proposal)
            subview.place(
                at      : CGPoint(x: bounds.minX, y: bounds.minY),
                anchor  : .topLeading,
                proposal: ProposedViewSize(natural)
            )
        }
    }

    private nonisolated struct BottomClip: Shape {

        let bottomExtension: CGFloat

        func path(in rect: CGRect) -> Path {
            Path(
                CGRect(
                    x     : rect.minX,
                    y     : rect.minY,
                    width : rect.width,
                    height: max(0, rect.height + bottomExtension)
                )
            )
        }
    }
}
#endif
