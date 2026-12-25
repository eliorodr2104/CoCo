#if os(macOS)
import SwiftUI

/// What is on the diff's glass: what the files are compared with, and all of them under each other, one with its
/// changed lines open.
struct DiffCardContent: View {

    static let inset      : CGFloat = DiffTextView.margin
    static let headHeight : CGFloat = 50
    static let notesHeight: CGFloat = 40

    let changes: GitChangesViewModel
    let pieces : PieceFlight
    /// The glass is on its way to its place, and what is on it may come.
    let isShown: Bool
    let onClose: () -> Void

    /// The file shown, when its lines are put away.
    @State
    private var closed: String?

    /// The files are made once the glass has set off, and well before they come: with it they would hold it up for as
    /// long as they take.
    @State
    private var hasFiles = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                SectionWords(changes: changes, mark: .light)
                Spacer(minLength: 0)
                stepper
                GlyphButton(symbol: "xmark", label: "Close", help: "Close (Esc)", action: onClose)
            }
            .padding(.leading, Self.inset)
            .padding(.trailing, Self.inset - 7)
            .frame(height: Self.headHeight)
            .modifier(AssembledPart(order: 0, isShown: isShown))

            ZStack {
                if hasFiles {
                    SectionPager(sections: changes.comparisons, chosen: changes.comparison, page: list)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !changes.notesToSend.isEmpty {
                NotesBar(changes: changes, pieces: pieces)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changes")
        .onChange(of: opened) { closed = nil }
        .task {
            // For as long as a frame takes, or they would still be made in the first one.
            try? await Task.sleep(for: .milliseconds(16))
            hasFiles = true
        }
    }

    /// The file whose lines are there. The one before stays open until they are, so that the list moves only once.
    private var opened: String? { changes.document?.path ?? changes.selectedPath }

    private func list(of comparison: GitComparison) -> some View {
        DiffFileList(
            changes   : changes,
            comparison: comparison,
            opened    : opened,
            closed    : closed,
            isShown   : isShown,
            pieces    : pieces,
            onPress   : press
        )
    }

    /// Opens a file in place of the one that is open, or puts its lines away.
    private func press(_ file: GitFileChange) {
        guard file.path == changes.selectedPath else { return changes.select(file) }

        withAnimation(reducesMotion ? nil : SectionTransition.animation) {
            closed = closed == nil ? file.path : nil
        }
    }

    @ViewBuilder
    private var stepper: some View {
        let count = changes.files.count
        if count > 1, let position = changes.position {
            HStack(spacing: 0) {
                GlyphButton(symbol: "chevron.up", label: "Previous file", help: "Previous file (←)") { changes.step(by: -1) }
                Text("\(position + 1) of \(count)")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.identity)
                    .fixedSize()
                GlyphButton(symbol: "chevron.down", label: "Next file", help: "Next file (→)") { changes.step(by: 1) }
            }
        }
    }
}
#endif
