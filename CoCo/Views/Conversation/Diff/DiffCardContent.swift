#if os(macOS)
import SwiftUI

/// What is on the diff's glass: what the files are compared with, one file, and its changed lines.
struct DiffCardContent: View {

    static let inset     : CGFloat = DiffTextView.margin
    /// All that is not the lines.
    static let headHeight: CGFloat = 110

    let changes: GitChangesViewModel
    let pieces : PieceFlight
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ComparisonWords(model: changes)
                Spacer(minLength: 12)
                GlyphButton(symbol: "xmark", label: "Close", help: "Close (Esc)", action: onClose)
            }
            .padding(.leading, Self.inset)
            .padding(.trailing, Self.inset - 7)
            .padding(.top, 12)

            if let file = changes.selected {
                head(of: file)
                    .padding(.leading, Self.inset)
                    .padding(.trailing, Self.inset - 7)
                    .padding(.top, 14)
                    .padding(.bottom, 8)
            }

            lines
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !changes.notesToSend.isEmpty {
                NotesBar(changes: changes, pieces: pieces)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changes")
    }

    @ViewBuilder
    private var lines: some View {
        if let document = changes.document {
            DiffCodeView(changes: changes, document: document, pieces: pieces)
        } else if let note = changes.note ?? changes.emptyNote {
            Text(note)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(Self.inset)
        } else {
            Color.clear
        }
    }

    private func head(of file: GitFileChange) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(file.name)
                .font(.system(size: 13.5, weight: .semibold))
                .truncationMode(.middle)
                .layoutPriority(1)
            // Whole or not at all: a letter of it says nothing.
            ViewThatFits(in: .horizontal) {
                place(file.oldPath.map { "from \($0)" } ?? file.folder)
                place((file.folder as NSString).lastPathComponent)
                Color.clear
                    .frame(width: 0, height: 0)
            }
            FileFacts(change: file)
            Spacer(minLength: 8)
            ReviewedToggle(changes: changes, file: file)
            stepper
        }
        .lineLimit(1)
        .help(file.path)
    }

    private func place(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    @ViewBuilder
    private var stepper: some View {
        let count = changes.files.count
        if count > 1, let position = changes.position {
            HStack(spacing: 0) {
                GlyphButton(symbol: "chevron.left", label: "Previous file", help: "Previous file (←)") { changes.step(by: -1) }
                Text("\(position + 1) of \(count)")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.identity)
                    .fixedSize()
                GlyphButton(symbol: "chevron.right", label: "Next file", help: "Next file (→)") { changes.step(by: 1) }
            }
        }
    }
}
#endif
