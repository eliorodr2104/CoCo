#if os(macOS)
import AppKit

/// ComposerPasteboard extracts file URLs or a PNG/TIFF image from paste and drop operations.
enum ComposerPasteboard {

    static let imageTypes     : [NSPasteboard.PasteboardType] = [.png, .tiff]
    static let attachableTypes: Set<NSPasteboard.PasteboardType> = Set([.fileURL] + imageTypes)
    static let pastedImageName: String = "Pasted Image.png"

    /// Returns file URLs when present, otherwise a single pasted image, which `encoded` makes a PNG.
    static func sources(in pasteboard: NSPasteboard) -> [AttachmentSource] {
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options   : [.urlReadingFileURLsOnly: true]
        )
        let fileURLs = (objects as? [URL]) ?? []
        if !fileURLs.isEmpty {
            return fileURLs.map { .file($0) }
        }

        if let pngData = pasteboard.data(forType: .png) {
            return [.pasted(pngData, name: pastedImageName)]
        }

        // Encoding a whole screen takes long enough to feel, so it is left to `encoded`.
        if let tiffData = pasteboard.data(forType: .tiff) {
            return [.pasted(tiffData, name: pastedImageName)]
        }

        return []
    }

    /// `source` with a pasted TIFF turned into the PNG it is named after. Call it off the main thread.
    nonisolated static func encoded(_ source: AttachmentSource) -> AttachmentSource {
        guard case .pasted(let data, let name) = source,
              AttachmentKind.sniffed(data) == nil,
              let pngData = NSBitmapImageRep(data: data)?.representation(
                  using     : .png,
                  properties: [:]
              ) else { return source }

        return .pasted(pngData, name: name)
    }
}
#endif
