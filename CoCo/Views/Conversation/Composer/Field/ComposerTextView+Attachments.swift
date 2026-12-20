#if os(macOS)
import AppKit

extension ComposerTextView {

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        let defaultTypes = super.readablePasteboardTypes
        guard onAttach != nil else { return defaultTypes }

        // Prefer file URLs first so copied files attach instead of pasting paths, and images last.
        let imageTypes = ComposerPasteboard.imageTypes.filter { !defaultTypes.contains($0) }
        return [.fileURL] + defaultTypes.filter { $0 != .fileURL } + imageTypes
    }

    override func readSelection(
        from pasteboard: NSPasteboard,
        type           : NSPasteboard.PasteboardType
    ) -> Bool {
        guard let onAttach,
              ComposerPasteboard.attachableTypes.contains(type) else {
            return super.readSelection(
                from: pasteboard,
                type: type
            )
        }

        let sources = ComposerPasteboard.sources(in: pasteboard)
        guard !sources.isEmpty else {
            return super.readSelection(
                from: pasteboard,
                type: type
            )
        }

        onAttach(sources)
        return true
    }
}
#endif
