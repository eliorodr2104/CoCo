#if os(macOS)
import SwiftUI

/// One limit: its name, what is left of it, and the bar divided by account. While an account is pointed at, the line
/// tells all of that one.
struct PoolWindowBar: View {

    /// The name of the provider, for VoiceOver.
    let group  : String
    let window : PoolWindow
    let now    : Date
    /// How many accounts have room side by side.
    let perLine: Int

    @Binding
    var selection: String?

    var body: some View {
        let chosen = window.segments.count > 1 ? window.segments.first { $0.id == selection } : nil

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(window.title)
                    .font(.system(size: 12))
                    .fixedSize()
                Spacer(minLength: 8)
                Text(chosen.map(\.name) ?? resetWords)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .truncationMode(.middle)
                Text(chosen?.words ?? "\(PoolWording.percent(window.left)) left")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .layoutPriority(1)
            }
            .lineLimit(1)
            .contentTransition(.opacity)
            // Each part of the bar tells the same.
            .accessibilityElement(children: .combine)

            PoolSegments(title: "\(group), \(window.title)", segments: window.segments, perLine: perLine, selection: $selection)
        }
    }

    private var resetWords: String {
        guard let resetsAt = window.resetsAt, resetsAt > now else { return "" }
        let wait = CLIProxyPooledLimits.compactCountdown(until: resetsAt, from: now)
        return window.segments.count > 1 ? "next reset in \(wait)" : "resets in \(wait)"
    }
}
#endif
