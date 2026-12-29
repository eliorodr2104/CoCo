#if os(macOS)
import SwiftUI

/// Title and one-line purpose shared by the stages after the welcome screen. The back chevron
/// hangs in the margin, so the title starts on the same edge as the cards below it.
struct OnboardingStageHeader: View {

    let title   : String
    let subtitle: String
    let backHelp: String
    let onBack  : () -> Void

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 4
        ) {
            Text(title)
                .font(.title.weight(.bold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
                .overlay(alignment: .leading) {
                    OnboardingBackButton(
                        help  : backHelp,
                        action: onBack
                    )
                }

            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onboardingColumn()
        .padding(.top, OnboardingLayout.headerTop)
        .padding(.bottom, OnboardingLayout.headerSpacing)
    }
}
#endif
