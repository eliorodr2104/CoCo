#if os(macOS)
import SwiftUI

/// What there is to know of the file that is shown, beside the tabs: whether there are lines to choose between, which is
/// what its saving waits for, what an agent changed that can be taken back, and its language.
struct EditorDocumentStatus: View {

    let document: EditorDocument

    @Environment(\.cocoTheme)
    private var theme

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
            language
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .fixedSize()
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

    private var language: some View {
        let language = document.language
        let name     = language.isPlain ? "Text" : CodeLanguageStyle.name(forExtension: language.tag)

        return HStack(spacing: 5) {
            if language.isPlain {
                Image(systemName: "text.alignleft")
            } else if let icon = CodeLanguageStyle.image(for: language.tag, pointSize: 11) {
                Image(nsImage: icon)
            }
            Text(name)
            if language.isBasic {
                Text("Basic colors")
                    .fontWeight(.regular)
                    .foregroundStyle(.tertiary)
            }
        }
        .help(Self.support(of: language, called: name))
        .accessibilityElement()
        .accessibilityLabel("Language: \(name)")
        .accessibilityHint(Self.support(of: language, called: name))
    }

    static func support(of language: EditorLanguage, called name: String) -> String {
        if language.isPlain { return "Plain text" }
        return language.isBasic ? "Only comments, strings and numbers of \(name) have colors" : "\(name) has the colors it has in the chat"
    }
}
#endif
