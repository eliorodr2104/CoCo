#if os(macOS)
import Darwin
import Foundation

/// Why a shell did not start. Nothing ran then, neither in the folder nor anywhere else.
nonisolated enum ShellLaunchFailure: Error, Equatable {

    case folder(String, errno: Int32)
    case shell(String, errno: Int32)

    /// In words for the person.
    var reason: String {
        switch self {
        case .folder(let path, ENOENT), .folder(let path, ENOTDIR):
            "The folder \(path) isn't there."
        case .folder(let path, EACCES), .folder(let path, EPERM):
            "CoCo isn't allowed to open the folder \(path)."
        case .folder(let path, let code):
            "The folder \(path) can't be opened: \(String(cString: strerror(code)))."
        case .shell(let name, let code):
            "Couldn't open a terminal for \(name): \(String(cString: strerror(code)))."
        }
    }
}
#endif
