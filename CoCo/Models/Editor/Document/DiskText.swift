import CryptoKit
import Foundation

/// A text file as it was found on disk.
nonisolated struct DiskText: Sendable, Hashable {

    let text      : String
    let stamp     : FileStamp
    /// Of the bytes, the mark in front of them too.
    let digest    : SHA256Digest
    let form      : TextForm
    let isWritable: Bool
}
