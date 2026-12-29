/// What the window is for: a chat with its details beside it, or the project's files with the chat beside them.
nonisolated enum WorkspaceMode: String, Sendable, Hashable, CaseIterable {
    case chat
    case files

    var title: String {
        switch self {
        case .chat : "Chat"
        case .files: "Files"
        }
    }

    var symbol: String {
        switch self {
        case .chat : "bubble.left.and.bubble.right"
        case .files: "folder"
        }
    }
}
