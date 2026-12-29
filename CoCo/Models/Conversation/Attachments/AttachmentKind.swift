import Foundation

/// Supported attachment kinds for conversation messages.
nonisolated enum AttachmentKind: String, Sendable, Hashable, Codable, CaseIterable {
    case png, jpeg, gif, webp, pdf, text

    var mediaType: String {
        switch self {
        case .png: "image/png"
        case .jpeg: "image/jpeg"
        case .gif: "image/gif"
        case .webp: "image/webp"
        case .pdf: "application/pdf"
        case .text: "text/plain"
        }
    }

    var isImage: Bool {
        switch self {
        case .png, .jpeg, .gif, .webp: true
        case .pdf, .text: false
        }
    }

    var label: String {
        switch self {
        case .png: "PNG image"
        case .jpeg: "JPEG image"
        case .gif: "GIF image"
        case .webp: "WebP image"
        case .pdf: "PDF"
        case .text: "text file"
        }
    }

    var fileExtension: String {
        switch self {
        case .png: "png"
        case .jpeg: "jpg"
        case .gif: "gif"
        case .webp: "webp"
        case .pdf: "pdf"
        case .text: "txt"
        }
    }

    static let textExtensions: Set<String> = [
        "txt", "text", "md", "markdown", "csv", "tsv", "json", "jsonl", "xml", "yaml", "yml", "toml",
        "log", "ini", "conf", "cfg", "env", "html", "htm", "css", "js", "mjs", "ts", "tsx", "jsx",
        "swift", "py", "rb", "go", "rs", "java", "kt", "c", "h", "m", "mm", "cpp", "hpp", "cs",
        "php", "sh", "zsh", "bash", "sql", "r", "lua", "pl", "tex", "srt", "vtt",
    ]

    static func sniffed(_ prefix: Data) -> AttachmentKind? {
        let bytes = [UInt8](prefix.prefix(12))
        func starts(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            bytes.count >= offset + signature.count
                && Array(bytes[offset..<offset + signature.count]) == signature
        }
        if starts([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if starts([0xFF, 0xD8, 0xFF]) { return .jpeg }
        if starts(Array("GIF87a".utf8)) || starts(Array("GIF89a".utf8)) { return .gif }
        if starts(Array("RIFF".utf8)) && starts(Array("WEBP".utf8), at: 8) { return .webp }
        if starts(Array("%PDF-".utf8)) { return .pdf }
        return nil
    }

    static func detected(name: String, contents: Data) -> AttachmentKind? {
        if let sniffed = sniffed(contents) { return sniffed }
        let pathExtension = (name as NSString).pathExtension.lowercased()
        guard pathExtension.isEmpty || textExtensions.contains(pathExtension) else { return nil }
        return String(data: contents, encoding: .utf8) == nil ? nil : .text
    }
}
