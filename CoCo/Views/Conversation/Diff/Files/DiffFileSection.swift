#if os(macOS)
import SwiftUI

/// A file on the diff's glass: a line that says what happened to it, and under it its changed lines, in as much room as
/// they are given.
///
/// Equal to itself as long as it shows the same: the list is drawn again for every few files that it scrolls by, and
/// would draw all that are in sight with it. What it tells is told to the list, whichever of its closures it has.
struct DiffFileSection: View, Equatable {

    /// What there is under a file's name.
    private enum Lines: Equatable {

        case document(DiffDocument)
        /// Why there are none.
        case note(String)
    }

    private static let inset = DiffTextView.margin

    let changes   : GitChangesViewModel
    let comparison: GitComparison
    let file      : GitFileChange
    let isOpen    : Bool
    /// The room for its lines, whatever they take; nil while they are not made.
    let room      : CGFloat?
    /// Which end of them stays with the room's as it changes.
    let anchor    : VerticalAlignment
    /// What is on the glass may come, and its lines run down.
    let isShown   : Bool
    let pieces    : PieceFlight
    let onPress   : () -> Void
    /// Told how high its lines are, once they are there and whenever that changes.
    let onLines   : (CGFloat) -> Void

    /// Its lines as they last were, for while they close, or go out of sight with their part, and another one's are
    /// read.
    @State
    private var kept: Lines?

    @State
    private var isHovered = false

    static func == (left: DiffFileSection, right: DiffFileSection) -> Bool {
        left.changes === right.changes && left.comparison == right.comparison && left.file == right.file
            && left.isOpen == right.isOpen && left.room == right.room && left.anchor == right.anchor
            && left.isShown == right.isShown && left.pieces === right.pieces
    }

    var body: some View {
        VStack(spacing: 0) {
            head
            if let room, let lines = current ?? kept {
                show(lines)
                    .padding(.bottom, 14)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height, action: onLines)
                    .modifier(DiffFold(room: room, anchor: anchor))
                    .opacity(isOpen ? 1 : 0)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
                    .transition(.identity)
            }
        }
        // Moved by the ones above it as one thing.
        .geometryGroup()
        .onChange(of: current, initial: true) { _, new in
            if let new { kept = new }
        }
    }

    /// What is known of this file now; nil once another one is looked at.
    private var current: Lines? {
        guard room != nil, comparison == changes.comparison, changes.selectedPath == file.path else { return nil }
        if let document = changes.document, document.path == file.path { return .document(document) }

        return changes.note.map(Lines.note)
    }

    @ViewBuilder
    private func show(_ lines: Lines) -> some View {
        switch lines {
        case .document(let document):
            DiffCodeView(changes: changes, document: document, pieces: pieces, isShown: isShown)
        case .note(let note):
            Text(note)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, Self.inset + 18)
                .padding(.trailing, Self.inset)
                .padding(.vertical, 6)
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
                .frame(height: DiffFileLayout.head)
                .contentShape(Rectangle())
            }
            .buttonStyle(SteadyButtonStyle())
            .accessibilityLabel("\(file.name), \(file.status.label), \(file.additions ?? 0) lines added, \(file.deletions ?? 0) removed")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            ReviewedToggle(changes: changes, file: file)
        }
        .padding(.leading, Self.inset)
        .padding(.trailing, Self.inset - 7)
        .frame(height: DiffFileLayout.head)
        .onHover { isHovered = $0 }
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
