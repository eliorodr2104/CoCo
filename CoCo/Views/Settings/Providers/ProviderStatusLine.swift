#if os(macOS)
import AppKit
import SwiftUI

/// What came of a test, or what to do first: a symbol and one line. What does not fit is in its tooltip, and VoiceOver
/// reads all of it.
struct ProviderStatusLine: View {

    let text  : String
    let badge : ProviderBadge
    /// For the tooltip, after the words.
    var note  : String?
    /// Said quietly after the words, as far as there is room.
    var detail: String?
    /// All that was said behind the words, a click away.
    var output: String?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let line = Self.line(text)
        // One that was only found has nothing to be green about yet.
        let ink  = (badge == .ready ? nil : badge.color).map { SettingsInk.word($0, in: colorScheme, on: theme) }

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

            ProviderMorphText(text: line, size: 12.5, weight: ink == nil ? .regular : .medium, color: ink ?? .primary)
                .contentShape(Rectangle())
                .help([line, note].compactMap(\.self).joined(separator: "\n"))
                // Its letters are drawn, and cannot be selected.
                .contextMenu {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(line, forType: .string)
                    }
                }
                .layoutPriority(1)

            if let detail {
                Text(detail)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(detail)
                    .transition(.opacity)
            }
            if let output {
                ProviderOutputButton(output: output)
                    // It adds nothing to the height of the line.
                    .padding(.vertical, (18 - ProviderIconButton.side) / 2)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: badge)
    }

    /// What went wrong, with all that was said behind it.
    init(failure: ProviderFailure) {
        self.init(text: failure.line, badge: .failed, output: failure.output)
    }

    init(text: String, badge: ProviderBadge, note: String? = nil, detail: String? = nil, output: String? = nil) {
        self.text   = text
        self.badge  = badge
        self.note   = note
        self.detail = detail
        self.output = output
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
