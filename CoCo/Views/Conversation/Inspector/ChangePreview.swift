#if os(macOS)
import SwiftUI

/// The changed lines of the file chosen in the tree, under it, as wide as the column.
struct ChangePreview: View {

    let changes: GitChangesViewModel
    let file   : GitFileChange
    let pieces : PieceFlight
    let onShow : (_ words: @escaping () -> QuoteOrigin?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.primary.opacity(0.08)
                .frame(height: 1)

            HStack(spacing: 8) {
                DiffLink(action: onShow) {
                    HStack(spacing: 6) {
                        Text(file.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .truncationMode(.middle)
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(height: 24)
                }
                .help("Show the changes over the chat")
                .accessibilityLabel("Show \(file.name) over the chat")
                Spacer(minLength: 4)
                ReviewedToggle(changes: changes, file: file)
            }
            .lineLimit(1)
            .padding(.leading, DiffTextView.margin)
            .padding(.trailing, DiffTextView.margin - 2)
            .padding(.top, 12)
            .padding(.bottom, 6)

            if let document = changes.document {
                DiffCodeView(changes: changes, document: document, pieces: pieces)
            } else if let note = changes.note {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DiffTextView.margin)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
            }

            if !changes.notesToSend.isEmpty {
                NotesBar(changes: changes, pieces: pieces)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preview")
    }
}
#endif
