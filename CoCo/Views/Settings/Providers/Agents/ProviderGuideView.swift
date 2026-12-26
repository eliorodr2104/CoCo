#if os(macOS)
import SwiftUI

/// What to do now with an agent, the command for it when there is one, and the button.
struct ProviderGuideView: View {

    let guide   : ProviderGuide
    let isBusy  : Bool
    let onAction: (ProviderGuide.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Group {
                    if guide.badge == .failed {
                        ProviderErrorText(message: guide.next)
                    } else {
                        Text(guide.next)
                            .font(.system(size: 12))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ProviderActionButton(title: guide.action.title, isBusy: isBusy, isProminent: isProminent) {
                    onAction(guide.action)
                }
            }

            if let command = guide.command {
                ProviderCommandBox(command: command)
                    .transition(.opacity)
            }
        }
    }

    /// Only for what CoCo does by itself to get further. The rest looks again.
    private var isProminent: Bool {
        switch guide.action {
        case .setUp, .installAdapter, .useAdapter: true
        case .refresh, .test:                      false
        }
    }
}
#endif
