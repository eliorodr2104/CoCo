#if os(macOS)
import SwiftUI

/// The adapter that lets a CLI speak ACP, with its command to run by hand, and the way back from it.
struct ProviderAdapterBlock: View {

    let recommendation: ACPAdapterRecommendation
    let isUsingACP    : Bool
    let isInstalled   : Bool
    let isBusy        : Bool
    /// Whether the button for it is already above.
    let isOffered     : Bool
    let onInstall     : () -> Void
    let onUse         : () -> Void
    let onLeave       : () -> Void

    var body: some View {
        if isUsingACP {
            HStack(spacing: 8) {
                Text("In use: \(recommendation.executableName)")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                Spacer(minLength: 8)
                Button("Switch Back to CLI", action: onLeave)
            }
        } else if isInstalled {
            HStack(spacing: 8) {
                Text("\(recommendation.executableName) is installed on this Mac.")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
                Spacer(minLength: 8)
                if !isOffered {
                    Button("Connect with ACP", action: onUse)
                        .disabled(isBusy)
                }
            }
        } else {
            ProviderCommandBox(command: recommendation.installCommand)
            if !isOffered {
                Button("Install & Connect…", action: onInstall)
                    .disabled(isBusy)
            }
        }
    }
}
#endif
