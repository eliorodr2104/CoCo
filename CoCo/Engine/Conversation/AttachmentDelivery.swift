import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns a message and its files into what an agent really receives.
///
/// Each file goes in the richest form the agent says it takes: a picture, a PDF or a text as content, and
/// anything else as a link to where it is. What an agent cannot be given is never passed over in silence: a
/// link is listed in `links`, and a file that cannot be read stops the message.
nonisolated struct AttachmentDelivery: Equatable, Sendable {

    /// A text longer than this is linked, and the agent reads the parts it needs.
    static let maximumTextBytes      = 128 * 1024
    static let maximumTotalTextBytes = 512 * 1024
    /// Pictures and PDFs of one message. Base64 adds a third, and Claude takes 32 MB a request.
    static let maximumBinaryBytes    = 20 * 1024 * 1024
    /// Claude takes 5 MB a picture once in Base64, and no side over 8000 pixels.
    static let maximumPictureBytes   = 3_500_000
    static let maximumPictureSide    = 8_000
    /// The long side of a picture that had to be made smaller.
    static let reducedPictureSide    = 2_048

    private(set) var blocks: [ProviderContentBlock] = []
    /// The names of the files the agent was only told the place of.
    private(set) var links : [String] = []

    private var textBytes   = 0
    private var binaryBytes = 0

    @concurrent
    static func prepare(
        text        : String,
        attachments : [MessageAttachment],
        store       : AttachmentStore,
        capabilities: ProviderCapabilities
    ) async throws(AttachmentError) -> AttachmentDelivery {
        var delivery = AttachmentDelivery()
        if !text.isEmpty {
            delivery.blocks.append(.text(text))
        }
        for attachment in attachments {
            try delivery.add(attachment.name, at: store.url(of: attachment), capabilities)
        }
        return delivery
    }

    private mutating func add(
        _ name        : String,
        at url        : URL,
        _ capabilities: ProviderCapabilities
    ) throws(AttachmentError) {
        guard let values = try? url.resourceValues(
            forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .contentTypeKey]
        ) else { throw .missing(name) }
        guard FileManager.default.isReadableFile(atPath: url.path) else { throw .unreadable(name) }

        if values.isDirectory == true {
            return link(name, to: url, type: values.contentType)
        }
        // Opening a pipe or a device would wait for whoever is at the other end.
        guard values.isRegularFile == true, let file = try? FileHandle(forReadingFrom: url) else {
            throw .unreadable(name)
        }
        defer { try? file.close() }

        let size = values.fileSize ?? 0
        let kind = AttachmentKind.sniffed((try? file.read(upToCount: 12)) ?? Data())

        if kind == .pdf {
            if capabilities.pdfInput, size <= Self.maximumBinaryBytes - binaryBytes {
                guard let data = try? Data(contentsOf: url) else { throw .unreadable(name) }

                binaryBytes += data.count
                blocks.append(
                    .resource(
                        uri     : url.absoluteString,
                        name    : name,
                        mimeType: AttachmentKind.pdf.mediaType,
                        contents: .blob(data.base64EncodedString())
                    )
                )
            } else {
                link(name, to: url, type: .pdf)
            }
        } else if capabilities.imageInput, let picture = Self.picture(at: url, kind: kind, size: size),
                  picture.data.count <= Self.maximumBinaryBytes - binaryBytes {
            binaryBytes += picture.data.count
            // A picture travels without its name, and the message may speak of it by name.
            blocks.append(.text("Attached picture: \(name)"))
            blocks.append(.image(base64Data: picture.data.base64EncodedString(), mimeType: picture.mimeType))
        } else if kind == nil, capabilities.embeddedText, size <= Self.maximumTextBytes,
                  size <= Self.maximumTotalTextBytes - textBytes,
                  let data = try? Data(contentsOf: url), !data.contains(0),
                  let text = String(data: data, encoding: .utf8) {
            textBytes += data.count
            blocks.append(
                .resource(
                    uri     : url.absoluteString,
                    name    : name,
                    mimeType: values.contentType?.preferredMIMEType ?? AttachmentKind.text.mediaType,
                    contents: .text(text)
                )
            )
        } else {
            link(name, to: url, type: values.contentType)
        }
    }

    private mutating func link(_ name: String, to url: URL, type: UTType?) {
        links.append(name)
        blocks.append(.resourceLink(uri: url.absoluteString, name: name, mimeType: type?.preferredMIMEType))
    }

    // MARK: - Pictures

    /// The picture at `url` in a format every agent takes: as it is when it can be, else redrawn. `nil` when
    /// it is no picture, or one only a browser draws, such as an SVG.
    private static func picture(
        at url: URL,
        kind  : AttachmentKind?,
        size  : Int
    ) -> (data: Data, mimeType: String)? {
        guard let source     = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width      = properties[kCGImagePropertyPixelWidth] as? Int,
              let height     = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }

        if let kind, size <= maximumPictureBytes, max(width, height) <= maximumPictureSide {
            return (try? Data(contentsOf: url)).map { ($0, kind.mediaType) }
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform  : true,
            kCGImageSourceThumbnailMaxPixelSize         : min(max(width, height), reducedPictureSide),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        // A photograph is far smaller as a JPEG; what has clear parts, such as a screenshot, stays a PNG.
        let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        for kind in isOpaque ? [AttachmentKind.jpeg] : [.png, .jpeg] {
            if let data = encoded(image, as: kind), data.count <= maximumPictureBytes {
                return (data, kind.mediaType)
            }
        }
        return nil
    }

    private static func encoded(_ image: CGImage, as kind: AttachmentKind) -> Data? {
        let type = kind == .png ? UTType.png : .jpeg
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(
            destination,
            image,
            [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary
        )
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
