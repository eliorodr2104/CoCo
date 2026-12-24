#if os(macOS)
import SwiftUI

/// The top of an open provider: where it stands, what happens next, and the one button for it.
struct ProviderGuideView: View {

    let guide       : ProviderGuide
    let availability: ProviderAvailability
    /// Said in place of the button while something is under way.
    let progress    : String?
    let hasCopied   : Bool
    let onAction    : (ProviderGuide.Action) -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    ProviderStateDot(availability: availability)
                    Text(guide.state)
                        .font(.system(size: 13, weight: .medium))
                }
                Text(guide.next)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if let progress {
                SettingsProgress(text: progress)
            } else if let action = guide.action {
                Button(hasCopied ? "Copied" : action.title) { onAction(action) }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
#endif
