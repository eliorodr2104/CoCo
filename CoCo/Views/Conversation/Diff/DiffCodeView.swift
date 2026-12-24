#if os(macOS)
import SwiftUI

/// The changed lines of a file, which fade out at the end of the room they have, and under them the notes to send.
struct DiffCodeView: View {

    static let notesHeight: CGFloat = 40

    let changes : GitChangesViewModel
    let document: DiffDocument
    let pieces  : PieceFlight

    var body: some View {
        VStack(spacing: 0) {
            DiffScrollView(
                changes : changes,
                document: document,
                reviewed: changes.reviewedHunks,
                notes   : changes.notesShown,
                pieces  : pieces
            )
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 20)
                }
            }
            if document.leftOver > 0 {
                Text("\(document.leftOver) more lines are not shown")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
        }
    }
}
#endif
