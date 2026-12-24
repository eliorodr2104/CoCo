#if os(macOS)
import SwiftUI

/// What there is to look at, in words side by side, each with how many things it has. What marks the chosen one
/// slides from word to word.
struct SectionWords<Section: Hashable>: View {

    enum Mark {
        /// A line of light under it.
        case light
        /// A quiet ground behind it, for a choice within another one.
        case ground
    }

    /// How much is said of each, from all of it to what fits the narrowest column.
    private enum Fit {

        case full
        case short
        /// Only the chosen one is counted.
        case tight
        /// None is.
        case bare
    }

    static var groundHeight: CGFloat { 24 }

    let sections: [Section]
    let chosen  : Section
    var mark    = Mark.light
    let title   : (Section, _ isShort: Bool) -> String
    let help    : (Section) -> String
    /// Nil for one that is not counted, or not yet.
    var count   : (Section) -> Int? = { _ in nil }
    let onChoose: (Section) -> Void

    @Namespace
    private var marks

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            switch mark {
            case .light:
                words(.full, spacing: 22)
                words(.full, spacing: 16)
                words(.short, spacing: 14)
                words(.tight, spacing: 12)
                words(.bare, spacing: 8)
                    .font(.system(size: 11.5))
            case .ground:
                words(.full, spacing: 4)
                words(.short, spacing: 4)
                words(.tight, spacing: 2)
                words(.bare, spacing: 0)
            }
        }
        .font(.system(size: mark == .light ? 12.5 : 11.5))
        .lineLimit(1)
        .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: chosen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func words(_ fit: Fit, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(sections, id: \.self) { section in
                word(section, fit: fit, isChosen: section == chosen)
            }
        }
    }

    private func word(_ section: Section, fit: Fit, isChosen: Bool) -> some View {
        Button {
            onChoose(section)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(title(section, fit != .full))
                    .foregroundStyle(isChosen ? .primary : .secondary)
                    // As wide chosen or not, so that nothing beside it moves.
                    .fontWeight(.medium)
                if let count = count(section), fit == .full || fit == .short || fit == .tight && isChosen {
                    Text("\(count)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        // Gone at once: the words beside it close up over its place.
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
            }
            .fixedSize()
            .padding(.horizontal, mark == .light ? 0 : 10)
            .frame(height: mark == .light ? 26 : Self.groundHeight)
            .background { if isChosen, mark == .ground { ground } }
            .overlay(alignment: .bottom) { if isChosen, mark == .light { light } }
            .contentShape(Rectangle())
            .anchorPreference(key: SectionPlaces.self, value: .bounds) { [AnyHashable(section): $0] }
        }
        .buttonStyle(.plain)
        .help(help(section))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var ground: some View {
        Capsule()
            .fill(Color.primary.opacity(0.08))
            .matchedGeometryEffect(id: "mark", in: marks)
    }

    private var light: some View {
        let accent = Color(theme.accentColorName).legible(in: colorScheme, on: theme)

        return LinearGradient(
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
        .matchedGeometryEffect(id: "mark", in: marks)
    }
}

extension SectionWords where Section == GitComparison {

    /// The comparisons there are, each with how many files it has.
    init(changes: GitChangesViewModel, mark: Mark) {
        self.init(
            sections: changes.comparisons,
            chosen  : changes.comparison,
            mark    : mark,
            title   : { $1 ? $0.shortTitle : $0.displayTitle },
            help    : \.help,
            count   : changes.count,
            onChoose: changes.selectComparison
        )
    }
}
#endif
