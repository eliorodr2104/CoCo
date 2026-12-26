#if os(macOS)
import SwiftUI

/// What came of a test, or what to do first: a symbol and one line. What does not fit is in its tooltip, and VoiceOver
/// reads all of it.
struct ProviderStatusLine: View {

    let text : String
    let badge: ProviderBadge
    /// For the tooltip, after the words.
    var note : String?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let line = Self.line(text)
        let ink  = badge.color.map { SettingsInk.word($0, in: colorScheme, on: theme) }

        HStack(spacing: 9) {
            ZStack {
                if badge == .checking {
                    ProgressView()
                        .controlSize(.mini)
                        .transition(.opacity)
                } else {
                    Image(systemName: badge.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ink ?? SettingsInk.quiet)
                        .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                        .transition(.opacity)
                }
            }
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)

            Text(line)
                .font(.system(size: 12.5))
                .foregroundStyle(badge == .failed ? ink ?? .primary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .contentTransition(.opacity)
                .textSelection(.enabled)
                .help([line, note].compactMap(\.self).joined(separator: "\n"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: badge)
    }

    /// `text` without its line breaks: with them, only what is before the first would show.
    nonisolated static func line(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
#endif
