#if os(macOS)
import SwiftUI

/// ComposerModelPlaceholders stands where models will be in the picker, one row for each of `widths`, with a light over
/// them until they are there.
struct ComposerModelPlaceholders: View {

    let widths: [CGFloat]

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 2
        ) {
            ForEach(widths, id: \.self) { width in
                VStack(
                    alignment: .leading,
                    spacing  : 6
                ) {
                    ProviderShimmer(
                        width : width,
                        height: 10
                    )
                    ProviderShimmer(
                        width : 72,
                        height: 8
                    )
                }
                .frame(
                    maxWidth : .infinity,
                    minHeight: 40,
                    alignment: .leading
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading models")
    }
}
#endif
