#if os(macOS)
import AppKit

/// ComposerPasteboard extracts file URLs or a PNG/TIFF image from paste and drop operations.
enum ComposerPasteboard {

    static let imageTypes     : [NSPasteboard.PasteboardType] = [.png, .tiff]
    static let attachableTypes: Set<NSPasteboard.PasteboardType> = Set([.fileURL] + imageTypes)
    static let pastedImageName: String = "Pasted Image.png"

    /// Returns file URLs when present, otherwise a single pasted image encoded as PNG.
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

        if let tiffData = pasteboard.data(forType: .tiff),
           let pngData = NSBitmapImageRep(data: tiffData)?.representation(
               using     : .png,
               properties: [:]
           ) {
            return [.pasted(pngData, name: pastedImageName)]
        }

        return []
    }
}
#endif
