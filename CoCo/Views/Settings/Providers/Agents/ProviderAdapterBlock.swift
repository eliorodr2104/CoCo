#if os(macOS)
import SwiftUI

/// The adapter that lets a CLI speak ACP, with its command to run by hand, and the way back from it.
struct ProviderAdapterBlock: View {

    let adapter    : ACPAdapterRecommendation
    let isUsingACP : Bool
    let isInstalled: Bool
    let isBusy     : Bool
    /// Whether its command and the button for it are already above.
    let isOffered  : Bool
    let onInstall  : () -> Void
    let onUse      : () -> Void
    let onLeave    : () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProviderDetailRow(title: "ACP adapter") {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(words)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if isUsingACP {
                        Button("Switch Back to CLI", action: onLeave)
                    } else if !isOffered {
                        ProviderActionButton(
                            title : isInstalled ? "Connect with ACP" : "Install & Connect…",
                            isBusy: isBusy,
                            action: isInstalled ? onUse : onInstall
                        )
                    }
                }
            }
            if !isInstalled, !isOffered {
                ProviderCommandBox(command: adapter.installCommand)
            }
        }
    }

    private var words: String {
        if isUsingACP { return isInstalled ? "In use" : "In use, not found" }

        return isInstalled ? "Installed, not in use" : "Optional, to connect over ACP"
    }
}
#endif
