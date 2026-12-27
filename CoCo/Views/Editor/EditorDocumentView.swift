#if os(macOS)
import SwiftUI

/// An open file: its text with what there is to say of it above, or why there is none.
struct EditorDocumentView: View {

    let document: EditorDocument
    /// Opens the file in the app the system has for it.
    let onOpen  : (URL) -> Void
    /// What Esc does, where the file is only looked at.
    var onEscape: (() -> Void)?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Group {
            switch document.phase {
            case .opening:
                // It is there before anything about it could be read.
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel("Opening \(document.name)")
            case .open:
                VStack(spacing: 0) {
                    banner
                    if document.search.isOpen {
                        EditorSearchBar(search: document.search)
                            .transition(.opacity)
                    }
                    CodeEditor(document: document, onEscape: onEscape)
                }
                .animation(reducesMotion ? nil : .smooth(duration: 0.24), value: document.problem != nil)
                .animation(reducesMotion ? nil : .smooth(duration: 0.18), value: document.search.isOpen)
            case .failed(let problem):
                EditorFileNote(
                    problem : problem,
                    onOpen  : { onOpen(document.url) },
                    onRetry : { Task { await document.open() } },
                    onEscape: onEscape
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var banner: some View {
        if let problem = document.problem {
            ShellStatusBanner(
                tone       : .warning,
                title      : problem.bannerTitle,
                message    : problem.bannerMessage,
                actionTitle: document.isMissing ? "Restore File" : "Try Again",
                onAction   : {
                    Task {
                        if document.isMissing { await document.restore() } else { await document.save() }
                    }
                }
            )
            .padding(.bottom, 10)
            .transition(.opacity)
        }
    }
}
#endif
