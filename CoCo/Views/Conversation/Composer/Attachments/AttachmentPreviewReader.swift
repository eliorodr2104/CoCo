#if os(macOS)
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Reads what a card shows of a file, never on the main thread and never more than a glance: a reduced
/// picture, the first few kilobytes of a text, or how many items a folder holds.
nonisolated enum AttachmentPreviewReader {

    static let maximumBytes = 4_096
    static let lineCount    = 3
    static let lineLength   = 80
    /// A folder is counted up to here; past it, it just holds more.
    static let maximumItems = 1_000

    private static let pictureSize = CGSize(width: 160, height: 160)

    @concurrent
    static func read(
        _ source      : AttachmentSource,
        for attachment: MessageAttachment
    ) async -> AttachmentPreview {
        let known = AttachmentPreview(attachment)
        switch source {
            case .pasted(let data, _):
                let picture = await AttachmentThumbnails.reduce(data, size: pictureSize)
                return AttachmentPreview(
                    look: picture.map { .picture($0) } ?? .icon,
                    type: known.type,
                    size: known.size
                )
            case .file(let url):
                return await read(url, known: known)
        }
    }

    private static func read(
        _ url: URL,
        known: AttachmentPreview
    ) async -> AttachmentPreview {
        let values = try? url.resourceValues(
            forKeys: [.isDirectoryKey, .isPackageKey, .isRegularFileKey, .contentTypeKey]
        )
        if values?.isDirectory == true, values?.isPackage != true {
            return AttachmentPreview(look: .icon, type: "Folder", size: items(in: url), isFolder: true)
        }
        // Opening a pipe or a device would wait for whoever is at the other end.
        guard values?.isRegularFile == true || values?.isPackage == true else { return known }

        let isImage = values?.contentType?.conforms(to: .image) == true
        let look: AttachmentPreview.Look
        if values?.isRegularFile == true, isText(url, type: values?.contentType),
           let start = start(of: url),
           let lines = lines(in: start, language: url.pathExtension) {
            look = .text(lines)
        } else if isImage, let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                  // Quicker than Quick Look, which is left what this cannot read, such as an SVG.
                  let picture = await AttachmentThumbnails.reduce(data, size: pictureSize) {
            look = .picture(picture)
        } else if let thumbnail = await AttachmentThumbnails.make(url, size: pictureSize) {
            look = isImage ? .picture(thumbnail) : .page(thumbnail)
        } else {
            look = .icon
        }
        return AttachmentPreview(look: look, type: known.type, size: known.size)
    }

    /// Whether to try `url` as text; its bytes have the last word. The names CoCo knows come first, as the
    /// system takes a `.ts` for a video.
    private static func isText(_ url: URL, type: UTType?) -> Bool {
        if AttachmentKind.textExtensions.contains(url.pathExtension.lowercased()) { return true }
        guard let type, !type.isDynamic, type != .data else { return true }

        return [.plainText, .sourceCode, .json, .xml, .yaml, .propertyList].contains { type.conforms(to: $0) }
    }

    private static func start(of url: URL) -> Data? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }

        return try? file.read(upToCount: maximumBytes)
    }

    /// The first lines with something in them, or `nil` when `data` is not text.
    static func lines(
        in data : Data,
        language: String
    ) -> [AttributedString]? {
        guard !data.contains(0), let text = text(in: data) else { return nil }

        let shown = text
            .split(whereSeparator: \.isNewline)
            .lazy
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .prefix(lineCount)
            .map { $0.replacing("\t", with: "  ").prefix(lineLength) }
            .joined(separator: "\n")
        guard !shown.isEmpty else { return nil }

        var coloured = AttributedString(shown)
        for token in CodeTokenizer.tokens(in: shown, language: language) {
            if let range = Range(token.range, in: coloured) {
                coloured[range].swiftUI.foregroundColor = Color(nsColor: TranscriptColors.syntax(token.kind))
            }
        }
        return coloured.characters
            .split(whereSeparator: \.isNewline)
            .map { AttributedString(coloured[$0.startIndex ..< $0.endIndex]) }
    }

    /// `data` as UTF-8, forgiving a last character cut in half where the reading stopped.
    private static func text(in data: Data) -> String? {
        for cut in 0 ... (data.count == maximumBytes ? 3 : 0) {
            if let text = String(data: data.dropLast(cut), encoding: .utf8) { return text }
        }
        return nil
    }

    private static func items(in folder: URL) -> String? {
        guard let items = FileManager.default.enumerator(
            at                        : folder,
            includingPropertiesForKeys: nil,
            options                   : [.skipsSubdirectoryDescendants, .skipsHiddenFiles]
        ) else { return nil }

        var count = 0
        while count < maximumItems, items.nextObject() != nil {
            count += 1
        }
        return count == maximumItems ? "\(maximumItems.formatted())+ items" : count == 1 ? "1 item" : "\(count) items"
    }
}
#endif
