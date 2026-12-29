#if os(macOS)
import SwiftUI

/// Shared frame of the screens after the agents: title and scrolling content. It tells
/// the content how much height there is to fill, so a large window is used instead of left empty.
struct OnboardingStageScaffold<Content: View>: View {

    let title       : String
    let subtitle    : String
    let backHelp    : String
    /// Id of the content to bring into view when it changes.
    var scrollTarget: AnyHashable?
    let onBack      : () -> Void

    @ViewBuilder
    let content     : (_ height: CGFloat) -> Content

    @State
    private var headerHeight: CGFloat = 98

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height - headerHeight - OnboardingLayout.sectionSpacing
            let height    = min(max(available, 0), OnboardingLayout.maxContentHeight)

            VStack(spacing: 0) {
                OnboardingStageHeader(
                    title   : title,
                    subtitle: subtitle,
                    backHelp: backHelp,
                    onBack  : onBack
                )
                .onGeometryChange(for: CGFloat.self) { header in
                    header.size.height
                } action: { newHeight in
                    headerHeight = newHeight
                }
                .onboardingEntrance(0)

                ScrollViewReader { reader in
                    ScrollView {
                        content(height)
                            .onboardingColumn()
                            .padding(.bottom, OnboardingLayout.sectionSpacing)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: scrollTarget) { _, target in
                        guard let target else { return }
                        withAnimation(.onboardingBox) {
                            reader.scrollTo(target)
                        }
                    }
                }
            }
            // Past the height cards can use, title and cards stay together, centered.
            .padding(.top, max(0, available - height) / 2)
        }
    }
}
#endif
