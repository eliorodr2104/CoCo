import Foundation

/// Input origin for a file or pasted image being attached to a draft.
nonisolated enum AttachmentSource: Sendable, Hashable {
    case file(URL)
    case pasted(Data, name: String)

    var name: String {
        switch self {
        case .file(let url): url.lastPathComponent
        case .pasted(_, let name): name
        }
    }
}
