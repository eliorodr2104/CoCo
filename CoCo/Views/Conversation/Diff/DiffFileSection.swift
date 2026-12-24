#if os(macOS)
import SwiftUI

/// A file on the diff's glass: a line that says what happened to it, and under it its changed lines while it is the
/// one that is open.
struct DiffFileSection: View {

    static let headHeight: CGFloat = 40
    private static let inset = DiffTextView.margin

    let changes   : GitChangesViewModel
    let comparison: GitComparison
    let file      : GitFileChange
    let isOpen    : Bool
    /// What is on the glass may come, and its lines run down.
    let isShown   : Bool
    let pieces    : PieceFlight
    let onPress   : () -> Void

    /// Its lines as they last were, for while its part goes out of sight and another one's are read.
    @State
    private var kept: DiffDocument?

    @State
    private var isHovered = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(spacing: 0) {
            head
            if isOpen {
                lines
                    .padding(.bottom, 14)
                    .transition(.opacity.animation(.easeOut(duration: 0.12)))
            }
        }
        // The files under it go down with its foot, and not over its lines.
        .clipped()
        // Moved by the ones above it as one thing.
        .geometryGroup()
        .onChange(of: current, initial: true) { _, new in
            if let new { kept = new }
        }
    }

    private var current: DiffDocument? {
        guard isOpen, comparison == changes.comparison, let document = changes.document, document.path == file.path else { return nil }

        return document
    }

    @ViewBuilder
    private var lines: some View {
        if let document = current ?? kept {
            DiffCodeView(changes: changes, document: document, pieces: pieces, isShown: isShown)
        } else if comparison == changes.comparison, let note = changes.note {
            Text(note)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, Self.inset + 18)
                .padding(.trailing, Self.inset)
                .padding(.vertical, 6)
        } else {
            Color.clear
                .frame(height: 200)
        }
    }

    private var head: some View {
        HStack(spacing: 4) {
            Button(action: onPress) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isHovered || isOpen ? .secondary : .tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .frame(width: 9)
                    Text(file.name)
                        .font(.system(size: 13, weight: isOpen ? .semibold : .medium))
                        .foregroundStyle(isOpen || isHovered || !changes.isReviewed(file) ? .primary : .secondary)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    // Whole or not at all: a letter of it says nothing.
                    ViewThatFits(in: .horizontal) {
                        place(file.oldPath.map { "from \($0)" } ?? file.folder)
                        place((file.folder as NSString).lastPathComponent)
                        Color.clear
                            .frame(width: 0, height: 0)
                    }
                    Spacer(minLength: 0)
                    FileFacts(change: file)
                }
                .lineLimit(1)
                .frame(height: Self.headHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(SteadyButtonStyle())
            .accessibilityLabel("\(file.name), \(file.status.label), \(file.additions ?? 0) lines added, \(file.deletions ?? 0) removed")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            ReviewedToggle(changes: changes, file: file)
        }
        .padding(.leading, Self.inset)
        .padding(.trailing, Self.inset - 7)
        .onHover { isHovered = $0 }
        .animation(reducesMotion ? nil : .smooth(duration: 0.2), value: isOpen)
        .help(file.path)
    }

    private func place(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize()
    }
}
#endif
