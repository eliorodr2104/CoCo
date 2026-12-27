/// What the window is for: a chat with its details beside it, or the project's files with the chat beside them.
nonisolated enum WorkspaceMode: Sendable, Hashable, CaseIterable {
    case chat
    case files

    var title: String {
        switch self {
        case .chat : "Chat"
        case .files: "Files"
        }
    }
}
