#if os(macOS)
import SwiftUI

/// What the files are compared with, in words side by side, each with how many files that gives. A line of light
/// under the chosen one slides from word to word.
struct ComparisonWords: View {

    let model: GitChangesViewModel

    @Namespace
    private var line

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            words(spacing: 18)
            words(spacing: 14, isShort: true)
        }
        .font(.system(size: 12.5))
        .lineLimit(1)
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.22), value: model.comparison)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Compared with")
    }

    private func words(spacing: CGFloat, isShort: Bool = false) -> some View {
        HStack(spacing: spacing) {
            ForEach(model.comparisons, id: \.self) { comparison in
                word(comparison, title: isShort ? comparison.shortTitle : comparison.displayTitle, isChosen: comparison == model.comparison)
            }
        }
    }

    private func word(_ comparison: GitComparison, title: String, isChosen: Bool) -> some View {
        Button {
            model.selectComparison(comparison)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(title)
                    .foregroundStyle(isChosen ? .primary : .secondary)
                    .fontWeight(isChosen ? .semibold : .regular)
                    .truncationMode(.middle)
                if let count = model.count(of: comparison) {
                    Text("\(count)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 24)
            .overlay(alignment: .bottom) {
                if isChosen {
                    let accent = Color(theme.accentColorName).legible(in: colorScheme)
                    LinearGradient(
                        stops: [
                            .init(color: accent.opacity(0), location: 0),
                            .init(color: accent, location: 0.22),
                            .init(color: accent, location: 0.78),
                            .init(color: accent.opacity(0), location: 1),
                        ],
                        startPoint: .leading,
                        endPoint  : .trailing
                    )
                    .frame(height: 1.5)
                    .matchedGeometryEffect(id: "line", in: line)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help(for: comparison))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func help(for comparison: GitComparison) -> String {
        switch comparison {
        case .uncommitted:      "Everything not committed in this checkout, whoever changed it"
        case .staged:           "What the next commit would have"
        case .branch(let base): "All that is different from \(base)"
        }
    }
}
#endif
