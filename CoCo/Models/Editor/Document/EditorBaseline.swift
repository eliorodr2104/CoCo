import CryptoKit
import Foundation

/// What the editor and the file last had in common, which both sides' changes are told from.
nonisolated struct EditorBaseline: Sendable, Hashable {

    /// The file's text, but for lines in conflict: those are as they were before either side changed them.
    private(set) var text: String
    let stamp : FileStamp
    /// Of the file when it was last looked at.
    let digest: SHA256Digest
    let form  : TextForm

    /// How many places are not as they are in the file.
    private var openPlaces: Int

    init(_ disk: DiskText) {
        text       = disk.text
        stamp      = disk.stamp
        digest     = disk.digest
        form       = disk.form
        openPlaces = 0
    }

    init(_ merge: LineMerge, with disk: DiskText) {
        text       = merge.base
        stamp      = disk.stamp
        digest     = disk.digest
        form       = disk.form
        openPlaces = merge.conflicts.count
    }

    /// No lines are in conflict, so `text` is all there is in the file.
    var isWhole: Bool { openPlaces == 0 }

    /// One side was chosen for the lines at a place: both are told from what is in the file there from now on.
    mutating func settle(
        _ place    : NSRange,
        as external: String
    ) {
        text        = (text as NSString).replacingCharacters(in: place, with: external)
        openPlaces -= 1
    }
}
