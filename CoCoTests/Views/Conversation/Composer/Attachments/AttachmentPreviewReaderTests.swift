import AppKit
import Foundation
import Testing
@testable import CoCo

@Suite("Attachment preview reader")
nonisolated struct AttachmentPreviewReaderTests {

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    private func preview(of url: URL, bytes: Int = 1_000) async -> AttachmentPreview {
        await AttachmentPreviewReader.read(
            .file(url),
            for: MessageAttachment(name: url.lastPathComponent, kind: .text, byteCount: bytes, file: "x")
        )
    }

    private func lines(_ preview: AttachmentPreview) -> [String]? {
        guard case .text(let lines) = preview.look else { return nil }

        return lines.map { String($0.characters) }
    }

    @Test("A text shows its first lines, without reading more than a glance of a huge one")
    func readsText() async throws {
        try await withFolder { folder in
            let url = folder.appending(path: "Store.swift")
            // The limit falls in the middle of a two-byte character.
            let text = "\n\nstruct Store {\n\tlet a = 1\n\n// è\n" + String(repeating: "è", count: 400_000)
            try Data(text.utf8).write(to: url)

            let preview = await preview(of: url)
            #expect(lines(preview) == ["struct Store {", "  let a = 1", "// è"])
            #expect(preview.type == "Swift")
        }
    }

    @Test("A file named as text that holds something else falls back to its kind")
    func refusesBinary() async throws {
        #expect(AttachmentPreviewReader.lines(in: Data([0x41, 0x00, 0x42]), language: "txt") == nil)
        #expect(AttachmentPreviewReader.lines(in: Data([0xFF, 0xFE, 0x41]), language: "txt") == nil)
        #expect(AttachmentPreviewReader.lines(in: Data("  \n\n".utf8), language: "txt") == nil)
    }

    @Test("A folder tells how many items it holds")
    func countsItems() async throws {
        try await withFolder { folder in
            for name in ["a", "b", "c"] {
                try Data().write(to: folder.appending(path: name))
            }
            let preview = await preview(of: folder, bytes: 0)
            #expect(preview.isFolder)
            #expect(preview.size == "3 items")
        }
    }

    @Test("A pipe is never opened, and a file that is gone keeps its plain card", .timeLimit(.minutes(1)))
    func survivesOddFiles() async throws {
        try await withFolder { folder in
            let pipe = folder.appending(path: "pipe.txt")
            #expect(mkfifo(pipe.path, 0o600) == 0)
            #expect(await lines(preview(of: pipe)) == nil)

            let gone = await preview(of: folder.appending(path: "gone.zip"))
            #expect(gone.type == "ZIP")
            #expect(gone.size != nil)
        }
    }

    @Test("An image becomes a small picture; a pasted TIFF is made the PNG it is named after")
    func reducesImages() async throws {
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )
        )
        let tiff = try #require(bitmap.tiffRepresentation)
        let source = ComposerPasteboard.encoded(.pasted(tiff, name: "Pasted Image.png"))
        guard case .pasted(let data, _) = source else { return }

        #expect(AttachmentKind.sniffed(data) == .png)
        let preview = await AttachmentPreviewReader.read(
            source,
            for: MessageAttachment(name: "Pasted Image.png", kind: .png, byteCount: data.count, file: "x")
        )
        guard case .picture(let picture) = preview.look else {
            Issue.record("No picture")
            return
        }
        #expect(picture.width == 320)
    }
}
