#if os(macOS)
import SwiftUI

/// A file of the project that is only looked at, in `Details` beside the chat, and the way from it to the editor.
struct FilePreview: View {

    let document: EditorDocument
    /// The one it was opened at, counted from 1.
    let line    : Int?
    /// Goes to the same line in the editor.
    let onEdit  : () -> Void
    /// Opens the file in the app the system has for it.
    let onOpen  : (URL) -> Void
    let onClose : () -> Void

    var body: some View {
        VStack(spacing: 0) {
            head
            EditorDocumentView(document: document, onOpen: onOpen, onEscape: onClose)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preview of \(document.name)")
    }

    /// The editor could not show it either.
    private var isFailed: Bool {
        if case .failed = document.phase { true } else { false }
    }

    /// The folder it is in, and the line it was opened at. Its name is above.
    private var place: String {
        let folder = document.file.map { ($0.relativePath as NSString).deletingLastPathComponent } ?? ""
        return [folder, line.map { "Line \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var head: some View {
        HStack(spacing: 9) {
            if let icon = FileExtensionIcon.image(forExtension: (document.name as NSString).pathExtension, pointSize: 18) {
                Image(nsImage: icon)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(document.name)
                    .font(.system(size: 13, weight: .semibold))
                    .truncationMode(.middle)
                if !place.isEmpty {
                    Text(place)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .truncationMode(.head)
                }
            }
            .lineLimit(1)
            .help(document.file?.relativePath ?? document.name)
            Spacer(minLength: 8)
            if !isFailed {
                Button("Open in Editor", systemImage: "square.and.pencil", action: onEdit)
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.regular)
                    .fixedSize()
                    .help(line.map { "Open it in the editor, on line \($0)" } ?? "Open it in the editor")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
#endif
