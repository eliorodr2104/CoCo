#if os(macOS)
import SwiftUI

/// How many notes were written about the changes, whatever file they are on, and the way to put them all in the
/// message.
struct NotesBar: View {

    let changes: GitChangesViewModel
    let pieces : PieceFlight

    var body: some View {
        let count = changes.notesToSend.count

        HStack(spacing: 12) {
            Text(count == 1 ? "1 note" : "\(count) notes")
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("Add to message") {
                pieces.onTakeNotes(changes.takeNotes())
            }
            .buttonStyle(.plain)
            .fontWeight(.medium)
            .pointerStyle(.link)
            .help("Put every note in your message, with the lines it is about")
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .padding(.horizontal, DiffTextView.margin)
        .frame(height: DiffCardContent.notesHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notes")
    }
}
#endif
