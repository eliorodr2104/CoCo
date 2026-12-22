import SwiftUI

/// Supercircle card on the theme's surface. Content nested in it should use `innerRadius`
/// so both corners stay concentric.
struct CoCoCard<Content: View>: View {

    @Environment(\.cocoTheme)
    private var theme

    private let padding: CGFloat
    private let content: Content

    init(
        padding             : CGFloat = 12,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.content = content()
    }

    var innerRadius: CGFloat {
        CoCoRadii.concentric(outer: CoCoRadii.card, padding: padding)
    }

    var body: some View {
        content
            .padding(padding)
            .background(Color(theme.surfaceColorName))
            .clipShape(CoCoRadii.shape(CoCoRadii.card))
            .overlay {
                CoCoRadii.shape(CoCoRadii.card)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
    }
}

#Preview("CoCo Card · Dark") {
    CoCoCard {
        Text("Nested tile")
            .padding(12)
            .background(
                Color.primary.opacity(0.06),
                in: CoCoRadii.shape(CoCoRadii.concentric(outer: CoCoRadii.card, padding: 12))
            )
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("CoCo Card · Light") {
    CoCoCard {
        Text("Nested tile")
            .padding(12)
            .background(
                Color.primary.opacity(0.06),
                in: CoCoRadii.shape(CoCoRadii.concentric(outer: CoCoRadii.card, padding: 12))
            )
    }
    .padding()
    .preferredColorScheme(.light)
}
