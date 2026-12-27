import Foundation

/// Why a file is not shown or not written. What is in it is never part of the answer.
nonisolated enum EditorFileProblem: Error, Sendable, Hashable {
    case missing
    /// It is somewhere else than in the project, or a link in the project leads there.
    case outsideProject
    /// A folder, or something else that has no text.
    case notAFile
    /// Not in UTF-8, or not text at all.
    case notText
    case tooLarge(limit: Int)
    /// A line so long that laying it out would stop the app.
    case longLine
    case notPermitted
    /// Others wrote it again and again while it was to be written.
    case busy
    /// In the system's own words.
    case failed(String)

    /// From what the system said last.
    init(errno code: Int32) {
        self = switch code {
        case ENOENT, ENOTDIR : .missing
        // A link where there was none when the file was looked for.
        case ELOOP           : .outsideProject
        case EACCES, EPERM   : .notPermitted
        case EISDIR          : .notAFile
        default              : .failed(String(cString: strerror(code)))
        }
    }
}
