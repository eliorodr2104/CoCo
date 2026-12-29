#if os(macOS)
import SwiftUI

/// The line an agent is started with, to read and to copy: on one line where it fits, and else with a line for each
/// flag, set in under the executable.
struct ProviderCommandLineView: View {

    private static let indent: CGFloat = 22

    let command: ProviderCommandLine

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("$")
                .foregroundStyle(SettingsInk.quiet)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                line(command.words)
                    .fixedSize()
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(command.groups.enumerated()), id: \.offset) { index, words in
                        line(words)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, index == 0 ? 0 : Self.indent)
                    }
                }
            }
            .lineSpacing(4)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(command.text)
            ProviderCopyButton(title: "Copy Command", text: command.text)
                // It adds nothing to the height of a line.
                .padding(.vertical, -6)
        }
        .font(.system(size: 12, design: .monospaced))
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .providerWell()
    }

    private func line(_ words: [[ProviderCommandLine.Token]]) -> Text {
        Text(ProviderCommandLine.highlighted(words, in: colorScheme, on: theme))
    }
}
#endif
