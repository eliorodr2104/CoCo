#if os(macOS)
import SwiftUI

/// A `PoolIssue`: what it is, what to do about it, and behind a button what the server said.
struct PoolIssueView: View {

    let issue: PoolIssue

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let ink = issue.color.map { SettingsInk.word($0, in: colorScheme, on: theme) }

        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: issue.symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink ?? SettingsInk.quiet)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(issue.title)
                    .font(.system(size: 12.5, weight: ink == nil ? .regular : .medium))
                    .foregroundStyle(ink == nil ? SettingsInk.quiet : .primary)
                if let fix = issue.fix {
                    Text(fix)
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let detail = issue.detail {
                ProviderOutputButton(output: detail)
                    // It adds nothing to the height of the words.
                    .padding(.vertical, -6)
            }
        }
    }
}

extension PoolIssue {

    /// Nil for what is no fault.
    nonisolated var color: Color? {
        switch weight {
        case .note:    nil
        case .warning: .orange
        case .fault:   .red
        }
    }

    nonisolated var symbol: String {
        switch weight {
        case .note:    "info.circle"
        case .warning: "exclamationmark.triangle.fill"
        case .fault:   "exclamationmark.circle.fill"
        }
    }
}
#endif
