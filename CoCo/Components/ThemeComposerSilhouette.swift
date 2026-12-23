#if os(macOS)
import SwiftUI

/// Miniature silhouette of CoCo's real `ComposerBox` for theme preview swatches:
/// a continuous rounded container with a top-left placeholder line and a bottom control row
/// housing the attach affordance, model indicator, and circular send button inside the box.
struct ThemeComposerSilhouette: View {

    let theme: CoCoTheme

    var body: some View {
        let box = RoundedRectangle(cornerRadius: 7, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color.primary.opacity(0.24))
                .frame(width: 28, height: 2.5)
                .padding(.top, 6)
                .padding(.leading, 7)

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                Circle()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 4.5, height: 4.5)

                Spacer(minLength: 4)

                Capsule()
                    .fill(Color.primary.opacity(0.18))
                    .frame(width: 18, height: 2.5)

                Circle()
                    .fill(Color(theme.accentColorName))
                    .frame(width: 9.5, height: 9.5)
            }
            .padding(.leading, 7)
            .padding(.trailing, 4)
            .padding(.bottom, 4)
        }
        .frame(height: 26)
        .background(Color(theme.surfaceColorName), in: box)
        .overlay {
            box.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
    }
}

#Preview("Composer Silhouette · Dark") {
    VStack(spacing: 10) {
        ForEach(CoCoTheme.allCases) { theme in
            ThemeComposerSilhouette(theme: theme)
                .padding(8)
                .background(Color(theme.groundColorName), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
    .padding()
    .frame(width: 180)
    .preferredColorScheme(.dark)
}

#Preview("Composer Silhouette · Light") {
    VStack(spacing: 10) {
        ForEach(CoCoTheme.allCases) { theme in
            ThemeComposerSilhouette(theme: theme)
                .padding(8)
                .background(Color(theme.groundColorName), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
    .padding()
    .frame(width: 180)
    .preferredColorScheme(.light)
}
#endif
