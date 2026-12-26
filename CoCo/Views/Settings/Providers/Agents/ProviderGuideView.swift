#if os(macOS)
import SwiftUI

/// What to do now with an agent, on one line with the button for it, and the command to run when there is one.
struct ProviderGuideView: View {

    let guide   : ProviderGuide
    let isBusy  : Bool
    let onAction: (ProviderGuide.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ProviderStatusLine(text: guide.next, badge: guide.badge, detail: guide.detail, output: guide.output)

                if guide.action.isPlain {
                    ProviderIconButton(title: guide.action.title, symbol: guide.action.symbol, isBusy: isBusy, action: act)
                } else {
                    ProviderActionButton(title: guide.action.title, symbol: guide.action.symbol, isBusy: isBusy, action: act)
                }
            }

            if let command = guide.command {
                ProviderCommandBox(command: command, onRan: guide.action.isPlain ? { act() } : nil)
                    .transition(.opacity)
            }
        }
    }

    private func act() {
        onAction(guide.action)
    }
}
#endif
