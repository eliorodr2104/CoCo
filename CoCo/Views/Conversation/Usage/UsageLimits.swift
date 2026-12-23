#if os(macOS)
import SwiftUI

/// How much of the Codex plan is used, while the answer is less than an hour old. It keeps its line
/// from the start, so an answer that comes late moves nothing.
struct UsageLimits: View {

    static let maximumAge: TimeInterval = 60 * 60

    let limits: ProviderLimits?

    private var fresh: ProviderLimits? {
        limits.flatMap { Date.now.timeIntervalSince($0.readAt) < Self.maximumAge ? $0 : nil }
    }

    var body: some View {
        HStack(spacing: 18) {
            if let fresh {
                Text("Codex plan")
                    .usageCaption()
                ForEach(fresh.windows, id: \.self) { window in
                    HStack(spacing: 7) {
                        Text(Self.name(of: window.minutes))
                            .usageCaption()
                        Capsule()
                            .fill(.primary.opacity(0.1))
                            .frame(width: 72, height: 3)
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .frame(width: 72 * min(max(window.used, 0), 1))
                                    .usageInk()
                            }
                        Text(window.used.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                    }
                    .help(window.resetsAt.map { "Resets \($0.formatted(.relative(presentation: .named)))" } ?? "")
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(height: 16, alignment: .leading)
        .opacity(fresh == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: fresh == nil)
    }

    private static func name(of minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.weeks, .days, .hours], width: .abbreviated, maximumUnitCount: 1))
    }
}
#endif
