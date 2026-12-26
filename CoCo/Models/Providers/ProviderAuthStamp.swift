import Foundation

/// Which file is at a place and when it last changed, as the file system tells without opening it.
nonisolated struct ProviderAuthStamp: Sendable, Equatable {

    private let file       : UInt64
    private let seconds    : Int
    private let nanoseconds: Int

    /// Nil when there is nothing at `url`.
    init?(of url: URL) {
        var facts = stat()
        guard stat(url.path(percentEncoded: false), &facts) == 0 else { return nil }

        file        = UInt64(facts.st_ino)
        seconds     = facts.st_mtimespec.tv_sec
        nanoseconds = facts.st_mtimespec.tv_nsec
    }
}
