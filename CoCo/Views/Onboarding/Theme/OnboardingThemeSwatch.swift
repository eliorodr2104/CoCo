#if os(macOS)
import SwiftUI

/// A theme to pick, drawn in its own colors: a miniature of the app where there is room for one,
/// otherwise only the real composer silhouette on its ground.
struct OnboardingThemeSwatch: View {

    let theme     : CoCoTheme
    let isSelected: Bool
    let action    : () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        Button(action: action) {
            VStack(spacing: 6) {
                shape
                    .fill(Color(theme.groundColorName))
                    .overlay {
                        ViewThatFits(in: .vertical) {
                            miniature
                            ThemeComposerSilhouette(theme: theme)
                        }
                        .padding(7)
                    }
                    .overlay {
                        shape.strokeBorder(
                            isSelected ? Color(theme.accentColorName) : Color.primary.opacity(0.14),
                            lineWidth: isSelected ? 2 : 1
                        )
                    }
                    .frame(
                        minHeight  : 44,
                        idealHeight: 44,
                        maxHeight  : .infinity
                    )

                Text(theme.title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(theme.subtitle)
        .accessibilityLabel("\(theme.title) theme")
        .accessibilityHint(theme.subtitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var miniature: some View {
        VStack(
            alignment: .leading,
            spacing  : 5
        ) {
            Capsule()
                .fill(Color(theme.bubbleColorName))
                .frame(width: 44, height: 10)
                .frame(maxWidth: .infinity, alignment: .trailing)

            line(width: 64, opacity: 0.42)
            line(width: 40, opacity: 0.24)

            Spacer(minLength: 4)

            ThemeComposerSilhouette(theme: theme)
        }
    }

    private func line(
        width  : CGFloat,
        opacity: Double
    ) -> some View {
        Capsule()
            .fill(Color.primary.opacity(opacity))
            .frame(width: width, height: 4)
    }
}

#Preview("Theme Swatches · Dark") {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
        ForEach(CoCoTheme.allCases) { theme in
            OnboardingThemeSwatch(theme: theme, isSelected: theme == .nord) {}
                .frame(height: 112)
        }
    }
    .padding()
    .frame(width: 400)
    .preferredColorScheme(.dark)
}

#Preview("Theme Swatches · Light") {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
        ForEach(CoCoTheme.allCases) { theme in
            OnboardingThemeSwatch(theme: theme, isSelected: theme == .solarized) {}
                .frame(height: 112)
        }
    }
    .padding()
    .frame(width: 400)
    .preferredColorScheme(.light)
}
#endif
