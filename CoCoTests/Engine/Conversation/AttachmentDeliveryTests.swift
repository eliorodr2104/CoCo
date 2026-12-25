#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import CoCo

@Suite("Attachment delivery")
nonisolated final class AttachmentDeliveryTests {

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-delivery-\(UUID().uuidString)")
    private let everything = ProviderCapabilities(imageInput: true, embeddedText: true, pdfInput: true)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func file(_ name: String, _ data: Data) throws -> MessageAttachment {
        let url = folder.appending(path: name)
        try data.write(to: url)
        return MessageAttachment(name: name, kind: .text, byteCount: data.count, file: "x", path: url.path)
    }

    private func picture(_ width: Int, _ height: Int, as type: NSBitmapImageRep.FileType) throws -> Data {
        let image = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 3,
            hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        return try #require(image.representation(using: type, properties: [:]))
    }

    private func deliver(
        _ attachments : [MessageAttachment],
        text          : String = "",
        _ capabilities: ProviderCapabilities? = nil
    ) async throws -> AttachmentDelivery {
        try await AttachmentDelivery.prepare(
            text        : text,
            attachments : attachments,
            store       : AttachmentStore(folder: folder),
            capabilities: capabilities ?? everything
        )
    }

    @Test("A text, a picture and a PDF go as content, after the words")
    func sendsContents() async throws {
        let png = try picture(4, 4, as: .png)
        let pdf = Data("%PDF-1.4 tiny".utf8)
        let delivery = try await deliver(
            [try file("a.swift", Data("let a = 1".utf8)), try file("b.png", png), try file("c.pdf", pdf)],
            text: "Look"
        )

        #expect(delivery.links.isEmpty)
        #expect(delivery.blocks.count == 5)
        #expect(delivery.blocks[0] == .text("Look"))
        guard case .resource(_, "a.swift", _, .text("let a = 1")) = delivery.blocks[1],
              case .resource(_, "c.pdf", "application/pdf", .blob(let sent)) = delivery.blocks[4] else {
            Issue.record("Unexpected blocks: \(delivery.blocks)")
            return
        }
        // Its name goes with it: a picture has none of its own.
        #expect(delivery.blocks[2] == .text("Attached picture: b.png"))
        #expect(delivery.blocks[3] == .image(base64Data: png.base64EncodedString(), mimeType: "image/png"))
        #expect(Data(base64Encoded: sent) == pdf)
    }

    @Test("An agent that takes none of it is given links, and they are told apart")
    func linksWhatIsNotTaken() async throws {
        let files = [
            try file("a.swift", Data("let a = 1".utf8)),
            try file("b.png", try picture(4, 4, as: .png)),
            try file("c.pdf", Data("%PDF-1.4".utf8)),
        ]
        let delivery = try await deliver(files, ProviderCapabilities())
        #expect(delivery.links == ["a.swift", "b.png", "c.pdf"])
        #expect(delivery.blocks.allSatisfy { if case .resourceLink(let uri, _, _) = $0 { uri.hasPrefix("file:///") } else { false } })
    }

    @Test("Binaries, long texts and folders are never poured into the prompt")
    func linksTheRest() async throws {
        let files = [
            try file("backup.zip", Data([0x50, 0x4B, 0x03, 0x04, 0x00, 0xFF])),
            try file("long.log", Data(repeating: 0x61, count: AttachmentDelivery.maximumTextBytes + 1)),
            MessageAttachment(name: "folder", kind: .text, byteCount: 0, file: "x", path: folder.path),
        ]
        let delivery = try await deliver(files)
        #expect(delivery.links == ["backup.zip", "long.log", "folder"])
    }

    @Test("Texts share a budget; what is past it is linked")
    func sharesABudget() async throws {
        let text  = Data(repeating: 0x61, count: AttachmentDelivery.maximumTextBytes)
        let files = try (0..<5).map { try file("\($0).txt", text) }
        let delivery = try await deliver(files)
        #expect(delivery.links == ["4.txt"])
    }

    @Test("A picture no agent takes, or too large, is redrawn")
    func redrawsPictures() async throws {
        let delivery = try await deliver([
            try file("scan.tiff", try picture(40, 20, as: .tiff)),
            try file("wide.png", try picture(9_000, 10, as: .png)),
        ])
        #expect(delivery.links.isEmpty)
        for case .image(let base64, let mimeType) in delivery.blocks {
            let data  = try #require(Data(base64Encoded: base64))
            let image = try #require(NSBitmapImageRep(data: data))
            #expect(AttachmentKind.sniffed(data)?.mediaType == mimeType)
            #expect(max(image.pixelsWide, image.pixelsHigh) <= AttachmentDelivery.reducedPictureSide)
        }
        #expect(delivery.blocks.count == 4)
    }

    @Test("A file that is gone stops the message and says which one")
    func refusesMissingFiles() async throws {
        let gone = MessageAttachment(name: "gone.pdf", kind: .pdf, byteCount: 1, file: "x", path: "/nowhere/gone.pdf")
        await #expect(throws: AttachmentError.missing("gone.pdf")) { try await self.deliver([gone], text: "Look") }
        #expect(AttachmentError.missing("gone.pdf").localizedDescription.contains("gone.pdf"))
    }

    @Test("ACP blocks have the shape of the protocol")
    func matchesTheProtocol() {
        let text = ProviderContentBlock.resource(uri: "file:///a.txt", name: "a.txt", mimeType: "text/plain", contents: .text("hi"))
        #expect(text.jsonValue() == .object([
            "type"    : .string("resource"),
            "resource": .object([
                "uri"     : .string("file:///a.txt"),
                "mimeType": .string("text/plain"),
                "text"    : .string("hi"),
            ]),
        ]))
        let advertised = ProviderCapabilities(json: .object([
            "promptCapabilities": .object(["image": .bool(true), "embeddedContext": .bool(true)]),
        ]))
        #expect(advertised.imageInput && advertised.embeddedText && !advertised.pdfInput)
    }
}
#endif
