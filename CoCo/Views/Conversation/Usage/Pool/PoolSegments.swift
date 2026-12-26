#if os(macOS)
import SwiftUI

/// A bar divided by account, with the name of each under its own part and how it stands under that. Many accounts take
/// several lines, for every name to have room.
struct PoolSegments: View {

    /// What the bar is of, for VoiceOver.
    let title   : String
    let segments: [NeonSegment]
    /// How many names have room side by side.
    let perLine : Int

    /// The account that is pointed at.
    @Binding
    var selection: String?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let lines   = Self.lines(of: segments, perLine: perLine)
        let columns = lines.first?.count ?? 1

        VStack(alignment: .leading, spacing: 12) {
            ForEach(lines, id: \.first?.id) { line in
                VStack(alignment: .leading, spacing: 6) {
                    NeonSegmentedBar(title: title, segments: line, columns: columns, selection: $selection)
                    HStack(alignment: .top, spacing: NeonSegmentedBar.gap) {
                        ForEach(line) { caption($0, in: line) }
                        ForEach(line.count..<columns, id: \.self) { _ in Color.clear.frame(height: 0) }
                    }
                    // Each part of the bar tells the same.
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func caption(_ segment: NeonSegment, in line: [NeonSegment]) -> some View {
        // As the part above it is.
        let isAside = selection != segment.id && line.contains { $0.id == selection }

        return VStack(alignment: .leading, spacing: 1) {
            Text(segment.label)
                .font(.system(size: 11.5, weight: .medium))
                .truncationMode(.middle)
            // Of a single one the line above the bar tells the figure.
            if segments.count > 1 || segment.isHatched {
                Text(segment.note)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(ink(of: segment))
            }
        }
        .lineLimit(1)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isAside ? 0.4 : 1)
        .contentShape(Rectangle())
        .onHover { isOver in
            if isOver {
                selection = segment.id
            } else if selection == segment.id {
                selection = nil
            }
        }
        .help(segment.tooltip)
    }

    /// Coloured only for what is worth a look.
    private func ink(of segment: NeonSegment) -> Color {
        switch segment.level {
        case .low:           SettingsInk.word(.orange, in: colorScheme, on: theme)
        case .critical:      SettingsInk.word(.red, in: colorScheme, on: theme)
        case .steady, nil:   SettingsInk.quiet
        }
    }

    /// As even as they can be, the longest first.
    nonisolated static func lines(
        of segments: [NeonSegment],
        perLine    : Int
    ) -> [[NeonSegment]] {
        guard !segments.isEmpty, perLine > 0 else { return [] }

        let count   = (segments.count + perLine - 1) / perLine
        let columns = (segments.count + count - 1) / count
        return stride(from: 0, to: segments.count, by: columns).map {
            Array(segments[$0..<min($0 + columns, segments.count)])
        }
    }
}
#endif
