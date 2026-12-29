#if os(macOS)
import SwiftUI

/// The line every row of the MCP list starts with: a symbol, what the row is, and its controls. An
/// open row keeps this line in place: the symbol and every letter turn into the new ones.
struct OnboardingMCPRowHeader<Badges: View, Controls: View>: View {

    let symbol  : String
    let title   : String
    let subtitle: String

    @ViewBuilder
    let badges  : Badges
    @ViewBuilder
    let controls: Controls

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private static var morphDuration: CFTimeInterval { 0.45 }

    private static var titleFont: NSFont {
        .systemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize,
            weight: .medium
        )
    }

    private static var subtitleFont: NSFont {
        .monospacedSystemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize,
            weight: .regular
        )
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                .frame(width: 20)
                .accessibilityHidden(true)

            // The labels carry room for their blur, which the negative spacing takes back.
            VStack(
                alignment: .leading,
                spacing  : -3
            ) {
                HStack(spacing: 4) {
                    MetalBlurText(
                        title,
                        font    : Self.titleFont,
                        duration: Self.morphDuration
                    )
                    .layoutPriority(1)
                    .accessibilityHidden(true)

                    badges
                }

                MetalBlurText(
                    subtitle,
                    font      : Self.subtitleFont,
                    textColor : .secondary,
                    duration  : Self.morphDuration,
                    fillsWidth: true
                )
                .help(subtitle)
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(title), \(subtitle)")

            controls
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .padding(.vertical, 8)
        .frame(minHeight: 50)
    }
}
#endif
