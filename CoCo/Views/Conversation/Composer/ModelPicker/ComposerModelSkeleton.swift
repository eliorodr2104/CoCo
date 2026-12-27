#if os(macOS)
import SwiftUI

/// ComposerModelSkeleton stands for the rail and the models of the picker while neither is known yet.
struct ComposerModelSkeleton: View {

    let tileCount: Int
    let railWidth: CGFloat

    var body: some View {
        // The light crosses all of the scroll view its places are in, and all of the window when they are in none.
        ScrollView(
            .vertical,
            showsIndicators: false
        ) {
            HStack(
                alignment: .top,
                spacing  : 0
            ) {
                VStack(spacing: 4) {
                    ForEach(0..<tileCount, id: \.self) { _ in
                        ProviderShimmer(
                            width : 36,
                            height: 36
                        )
                        .clipShape(CoCoRadii.shape(CoCoRadii.control))
                    }
                }
                .frame(width: railWidth)

                VStack(
                    alignment: .leading,
                    spacing  : 4
                ) {
                    ProviderShimmer(
                        width : 64,
                        height: 8
                    )
                    .frame(
                        height   : 20,
                        alignment: .bottom
                    )

                    ComposerModelPlaceholders(widths: [120, 96, 140, 108, 88, 128])
                }
                .padding(
                    .horizontal,
                    18
                )
                .padding(
                    .top,
                    4
                )
            }
        }
        .scrollDisabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading models")
    }
}
#endif
