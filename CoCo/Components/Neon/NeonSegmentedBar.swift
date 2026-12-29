#if os(macOS)
import SwiftUI

/// One line divided evenly among those who share something, each part lit as far as they have any left. The pointer or
/// the arrow keys choose a part, and whoever shows the bar tells about it.
struct NeonSegmentedBar: View {

    /// Between two parts.
    static let gap: CGFloat = 4

    /// What it is of, for VoiceOver.
    let title   : String
    let segments: [NeonSegment]
    /// How many parts the whole width is for, when these are the rest of a longer line.
    var columns = 1

    /// The `id` of the part that is pointed at.
    @Binding
    var selection: String?

    var height = NeonBar.height

    @FocusState
    private var isFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: Self.gap) {
            if segments.isEmpty {
                NeonBar(fill: 0, color: .primary)
            }
            ForEach(segments) { segment in
                part(segment)
            }
            // An empty one is a part too.
            ForEach(max(segments.count, 1)..<max(segments.count, columns, 1), id: \.self) { _ in Color.clear }
        }
        .frame(height: height)
        .contentShape(.focusEffect, Capsule().inset(by: -4))
        .focusable(!segments.isEmpty, interactions: .activate)
        .focused($isFocused)
        .onChange(of: isFocused) {
            // Another bar of the same accounts may have the focus by now.
            let isHere = segments.contains { $0.id == selection }
            if isFocused {
                if !isHere { selection = segments.first?.id }
            } else if isHere {
                selection = nil
            }
        }
        .onMoveCommand { direction in
            switch direction {
            case .left:  selection = Self.neighbour(of: selection, in: segments, by: -1)
            case .right: selection = Self.neighbour(of: selection, in: segments, by: 1)
            default:     break
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.15), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func part(_ segment: NeonSegment) -> some View {
        let isChosen = selection == segment.id
        let isAside  = selection != nil && !isChosen && segments.contains { $0.id == selection }

        return NeonBar(
            fill     : segment.fill,
            color    : segment.level?.color(in: colorScheme, on: theme) ?? .primary.opacity(0.5),
            isSpent  : segment.condition == .spent,
            isHatched: segment.isHatched,
            roundEnds: Self.roundEnds(of: segment.id, in: segments),
            isLit    : isChosen
        )
        .opacity(isAside ? 0.4 : 1)
        .scaleEffect(y: isChosen && segments.count > 1 ? 1.4 : 1)
        .frame(maxWidth: .infinity)
        // Easier to hit than a line is.
        .contentShape(Rectangle().inset(by: -6))
        .onHover { isOver in
            if isOver {
                selection = segment.id
            } else if selection == segment.id {
                selection = nil
            }
        }
        .help(segment.tooltip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(segment.name)
        .accessibilityValue(segment.words)
    }

    nonisolated static func roundEnds(
        of id      : String,
        in segments: [NeonSegment]
    ) -> Edge.Set {
        var ends: Edge.Set = []
        if segments.first?.id == id { ends.insert(.leading) }
        if segments.last?.id == id { ends.insert(.trailing) }
        return ends
    }

    /// The part beside the chosen one, and itself at the ends. The first when none is.
    nonisolated static func neighbour(
        of id      : String?,
        in segments: [NeonSegment],
        by step    : Int
    ) -> String? {
        guard let index = segments.firstIndex(where: { $0.id == id }) else { return segments.first?.id }
        return segments.indices.contains(index + step) ? segments[index + step].id : id
    }
}
#endif
