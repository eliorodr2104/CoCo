#if os(macOS)
import SwiftUI

/// One window of a plan: how much of it is used and when it starts again.
struct PlanLimitRow: View {

    let window: ProviderLimits.Window

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let used = min(max(window.used, 0), 1)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(UsageWording.window(of: window.minutes))
                    .font(.system(size: 12))
                Spacer(minLength: 8)
                if let reset = window.resetsAt, reset > .now {
                    Text("resets \(reset.formatted(.relative(presentation: .named)))")
                        .usageCaption()
                }
                Text(window.used.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
            }
            Capsule()
                .fill(.primary.opacity(0.1))
                .frame(height: 4)
                .overlay {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(ContextRing.color(at: used, in: colorScheme, on: theme))
                            .frame(width: proxy.size.width * used)
                    }
                }
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
