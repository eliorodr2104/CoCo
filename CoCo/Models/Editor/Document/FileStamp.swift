import Foundation

/// How a file looks from outside. One that was written since has another.
nonisolated struct FileStamp: Sendable, Hashable {

    let modified   : Date
    let size       : Int
    let inode      : UInt64
    let permissions: mode_t

    init(_ status: stat) {
        modified    = Date(
            timeIntervalSince1970: TimeInterval(status.st_mtimespec.tv_sec) + TimeInterval(status.st_mtimespec.tv_nsec) / 1_000_000_000
        )
        size        = Int(status.st_size)
        inode       = UInt64(status.st_ino)
        permissions = status.st_mode & 0o7777
    }
}
