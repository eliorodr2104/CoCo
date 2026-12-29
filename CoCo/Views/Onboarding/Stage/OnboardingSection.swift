#if os(macOS)
import SwiftUI

/// System Settings-style group: a section title above one inset rounded card, both on the same edge.
/// A card that continues the group above it has no title.
struct OnboardingSection<Content: View>: View {

    var title      : String?
    /// Stretches the card to the height it is offered, so side-by-side cards end together.
    var fillsHeight: Bool = false
    /// Shared with the card this one opens from or closes into: the two are then one box that
    /// changes size, clipping what does not fit yet.
    var boxNamespace: Namespace.ID?

    @ViewBuilder
    let content: Content

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 8
        ) {
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                    .onboardingEntrance(boxNamespace == nil ? nil : 0)
                    .id(title)
            }

            if let boxNamespace {
                card
                    .matchedGeometryEffect(id: "box", in: boxNamespace)
                    .fixedSize(horizontal: false, vertical: !fillsHeight)
            } else {
                card
            }
        }
    }

    private var card: some View {
        let isBox = boxNamespace != nil

        return VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            content
        }
        .fixedSize(horizontal: false, vertical: isBox && !fillsHeight)
        // A box takes any height it passes through on the way, even less than its content.
        .frame(
            minWidth : isBox ? 0 : nil,
            maxWidth : .infinity,
            minHeight: isBox ? 0 : nil,
            maxHeight: isBox || fillsHeight ? .infinity : nil,
            alignment: .topLeading
        )
        .background(
            Color.primary.opacity(0.035),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
#endif
