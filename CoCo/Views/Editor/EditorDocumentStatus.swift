#if os(macOS)
import SwiftUI

/// What there is to do in the file that is shown, beside the tabs: whether there are lines to choose between, which is
/// what its saving waits for, and what an agent changed that can be taken back.
///
/// It takes no room where there is nothing, but stays there to say so once there is.
struct EditorDocumentStatus: View {

    let document: EditorDocument

    @Environment(\.cocoTheme)
    private var theme

    private var isEmpty: Bool { document.offered.isEmpty && document.conflicts.isEmpty }

    var body: some View {
        let changes = document.offered

        HStack(spacing: 14) {
            if !changes.isEmpty {
                Menu("\(changes.count) \(changes.count == 1 ? "change" : "changes")") {
                    Button("Show Next Change", action: document.revealHunk)
                    Button(changes.count == 1 ? "Keep Change" : "Keep All Changes", action: document.keepAll)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .monospacedDigit()
                .help("What an agent changed here, each with its own way back")
            }
            if !document.conflicts.isEmpty {
                Button { document.revealConflict() } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(theme.accentColorName))
                            .frame(width: 6, height: 6)
                        Text("\(document.conflicts.count) to choose")
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("The same lines were changed here and outside. Show the next ones. The file is saved once you choose.")
                .accessibilityHint("Goes to the next lines that were changed here and outside")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(SidebarInk.quiet)
        .fixedSize()
        .padding(.leading, isEmpty ? 0 : 10)
        .padding(.trailing, isEmpty ? 0 : 14)
        .onChange(of: document.conflicts.map(\.id)) { old, new in
            guard let first = document.conflicts.first(where: { !old.contains($0.id) }) else { return }

            AccessibilityNotification.Announcement(EditorConflictCard.words(for: first)).post()
        }
        .onChange(of: changes.map(\.id)) { old, new in
            let came = changes.filter { !old.contains($0.id) }
            guard let first = came.first, new.count > old.count else { return }

            let words = came.count == 1 ? EditorHunkCard.words(for: first) : "\(came.count) changes by \(first.provider?.title ?? "another app")"
            AccessibilityNotification.Announcement(words).post()
        }
    }
}
#endif
