#if os(macOS)
import SwiftUI

/// Asks what to do with a tab that is to be closed while its file has not all that was written in it.
struct EditorLeavingAlert: ViewModifier {

    let session: EditorSession?

    func body(content: Content) -> some View {
        content.alert(
            title,
            isPresented: Binding(get: { session?.leaving != nil }, set: { if !$0 { session?.leavingID = nil } }),
            presenting : session?.leaving
        ) { document in
            if document.conflicts.isEmpty {
                if document.isMissing {
                    Button("Restore File") { leave(document) { await document.restore() } }
                }
                Button("Close Without Saving", role: .destructive) { session?.discard(document.id) }
            } else {
                Button("Keep Mine") { leave(document) { await document.resolve(favoring: .local) } }
                Button(EditorConflictCard.acceptTitle(for: document.conflicts.first?.provider)) {
                    leave(document) { await document.resolve(favoring: .external) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { document in
            Text(Self.message(for: document))
        }
    }

    private var title: String {
        guard let document = session?.leaving else { return "" }

        return document.conflicts.isEmpty ? "“\(document.name)” is not saved" : "Which lines of “\(document.name)” do you want to keep?"
    }

    static func message(for document: EditorDocument) -> String {
        guard document.conflicts.isEmpty else {
            return "\(document.conflicts.first?.provider?.title ?? "Another app") changed the same lines as you. The file is saved once you choose."
        }

        let reason = document.problem.map { $0.bannerMessage + " " } ?? ""
        return reason + "What you wrote in it is lost when its tab closes."
    }

    /// Does what the person chose, and then closes the tab, which asks again if that was not enough.
    private func leave(
        _ document: EditorDocument,
        after step: @escaping () async -> Void
    ) {
        Task {
            await step()
            await session?.close(document.id)
        }
    }
}
#endif
