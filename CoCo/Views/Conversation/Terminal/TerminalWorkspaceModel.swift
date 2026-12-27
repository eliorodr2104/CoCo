#if os(macOS)
import Foundation
import Observation

/// Where each terminal of a chat is seen: on the card over the composer, in `Details`, or nowhere while it goes on.
///
/// Everything is asked by scope, so another chat finds its own terminals and nothing has to be told that the chat
/// changed. Only its chat counts: a terminal stays in reach when the chat's project gets another folder, and the
/// scope's folder is where new ones begin. Putting a terminal somewhere else never touches its shell: only
/// `terminateSession`, `cleanup` and `shutdownAll` end one. A terminal whose shell ended is kept for as long as it is
/// on the card or in `Details`.
@Observable
@MainActor
final class TerminalWorkspaceModel {

    /// What is on the card.
    enum Card: Equatable, Identifiable {

        case session(UUID)
        /// `command` could not be run: the chat has no folder, or it is not there any more.
        case missingFolder(command: String?, folder: URL?)

        var id: String {
            switch self {
            case .session(let id): id.uuidString
            case .missingFolder:   "missing folder"
            }
        }
    }

    private struct Workspace {

        /// In the order they were made.
        var sessions  : [any TerminalSessionProtocol] = []
        var card      : Card?
        /// In the order they came to `Details`.
        var dockedIDs : [UUID] = []
        var selectedID: UUID?

        func isSeen(_ id: UUID) -> Bool {
            card == .session(id) || dockedIDs.contains(id)
        }

        mutating func remove(_ id: UUID) {
            sessions.removeAll { $0.id == id }
            if card == .session(id) { card = nil }
            if let index = dockedIDs.firstIndex(of: id) {
                dockedIDs.remove(at: index)
                if selectedID == id {
                    selectedID = dockedIDs.isEmpty ? nil : dockedIDs[min(index, dockedIDs.count - 1)]
                }
            }
        }
    }

    /// By chat.
    private var workspaces: [UUID: Workspace] = [:]

    /// Deleted chats, for a terminal still being made for one.
    @ObservationIgnored
    private var closedThreads: Set<UUID> = []

    /// The terminal the person just asked for, which gets the keyboard once it is there: see `TerminalFocus`.
    private(set) var awaitsFocus: UUID?

    /// Called when the person puts a terminal away. Its shell can go on, with what was run in it over.
    @ObservationIgnored
    var onHide: (() -> Void)?

    private let registry: TerminalRegistry

    init(registry: TerminalRegistry) {
        self.registry = registry
    }

    // MARK: Reading

    func card(in scope: TerminalScope) -> Card? {
        workspaces[scope.threadID]?.card
    }

    func session(_ id: UUID) -> (any TerminalSessionProtocol)? {
        workspaces.values.lazy.flatMap(\.sessions).first { $0.id == id }
    }

    func cardSession(in scope: TerminalScope) -> (any TerminalSessionProtocol)? {
        guard case .session(let id) = card(in: scope) else { return nil }

        return session(id)
    }

    func dockedSessions(in scope: TerminalScope) -> [any TerminalSessionProtocol] {
        workspaces[scope.threadID]?.dockedIDs.compactMap(session) ?? []
    }

    /// The one shown in `Details`; nil when they show the project.
    func selectedTerminalID(in scope: TerminalScope) -> UUID? {
        workspaces[scope.threadID]?.selectedID
    }

    /// Those that go on out of sight. The docked ones are among them while `Details` are closed, and the one on the card
    /// while the chat is not on screen.
    func backgroundSessions(
        in scope    : TerminalScope,
        showsDetails: Bool = true,
        showsCard   : Bool = true
    ) -> [any TerminalSessionProtocol] {
        guard let workspace = workspaces[scope.threadID] else { return [] }

        return workspace.sessions.filter { session in
            let isSeen = showsCard && workspace.card == .session(session.id)
                || showsDetails && workspace.dockedIDs.contains(session.id)
            return !isSeen && !session.hasExited
        }
    }

    /// Those whose shell runs, of one chat or of all of them.
    func runningSessions(of threadID: UUID? = nil) -> [any TerminalSessionProtocol] {
        let sessions = threadID.map { workspaces[$0]?.sessions ?? [] } ?? workspaces.values.flatMap(\.sessions)
        return sessions.filter { if case .running = $0.state { true } else { false } }
    }

    /// Whether a terminal is among the tabs of `Details`.
    func isDocked(_ id: UUID) -> Bool {
        workspaces.values.contains { $0.dockedIDs.contains(id) }
    }

    /// Whether `id` was just asked for and may take the keyboard. Says so once.
    @discardableResult
    func takeFocusRequest(for id: UUID) -> Bool {
        guard awaitsFocus == id else { return false }

        awaitsFocus = nil
        return true
    }

    // MARK: Opening

    /// Runs `suggestion` at once in a terminal of its own, on the card. Without a folder to run it in, the card says so
    /// and nothing starts.
    func runCommand(
        _ suggestion: TerminalCommandSuggestion,
        scope       : TerminalScope,
        cwd         : URL?
    ) async {
        guard let cwd, await Self.isFolder(cwd) else {
            show(.missingFolder(command: suggestion.command, folder: cwd), in: scope)
            return
        }

        let title   = suggestion.command.split(whereSeparator: \.isNewline).first.map(String.init)
        let session = await makeSession(scope: scope, cwd: cwd, title: title)
        guard self.session(session.id) != nil else { return }

        show(.session(session.id), in: scope)
        session.sendCommand(suggestion.command, execute: true)
    }

    /// Starts a terminal in `Details`.
    @discardableResult
    func openNewTerminal(
        scope: TerminalScope,
        cwd  : URL
    ) async -> any TerminalSessionProtocol {
        let session = await makeSession(scope: scope, cwd: cwd, title: nil)
        session.startIfNeeded()
        dockCardSession(session.id)
        return session
    }

    func noteMissingFolder(in scope: TerminalScope) {
        show(.missingFolder(command: nil, folder: nil), in: scope)
    }

    // MARK: Moving

    /// Takes a terminal to `Details`, from the card or from the background, and shows it there.
    func dockCardSession(_ sessionID: UUID) {
        guard let scope = session(sessionID)?.scope else { return }

        change(scope) { workspace in
            if workspace.card == .session(sessionID) { workspace.card = nil }
            if !workspace.dockedIDs.contains(sessionID) { workspace.dockedIDs.append(sessionID) }
            workspace.selectedID = sessionID
        }
        awaitsFocus = sessionID
    }

    /// Brings a terminal back to the card, or shows it in `Details` when it is there.
    func reopenBackgroundSession(_ sessionID: UUID) {
        guard let scope = session(sessionID)?.scope else { return }

        if isDocked(sessionID) {
            selectTerminal(sessionID, in: scope)
        } else {
            show(.session(sessionID), in: scope)
        }
    }

    /// Shows a docked terminal in `Details` and gives it the keyboard, or shows the project again with nil.
    func selectTerminal(_ sessionID: UUID?, in scope: TerminalScope) {
        let docked = workspaces[scope.threadID]?.dockedIDs.first { $0 == sessionID }
        if workspaces[scope.threadID]?.selectedID != docked {
            change(scope) { $0.selectedID = docked }
        }
        if let docked { awaitsFocus = docked }
    }

    /// Puts the card away. A shell that runs goes on in the background, and one that ended goes with the card.
    func hideCard(in scope: TerminalScope) {
        guard let card = card(in: scope) else { return }

        change(scope) { $0.card = nil }
        if case .session = card { onHide?() }
    }

    // MARK: Ending

    func terminateSession(_ sessionID: UUID) async {
        if let scope = session(sessionID)?.scope {
            change(scope) { $0.remove(sessionID) }
        }
        await registry.removeAndTerminate(id: sessionID)
    }

    /// Ends every terminal of a deleted chat, in all the folders it had.
    func cleanup(threadID: UUID) async {
        closedThreads.insert(threadID)
        workspaces[threadID] = nil
        let sessions = await registry.allSessions().filter { $0.scope.threadID == threadID }
        await withTaskGroup(of: Void.self) { group in
            for session in sessions {
                group.addTask { [registry] in await registry.removeAndTerminate(id: session.id) }
            }
        }
    }

    /// Ends all of them, and returns when they are gone. More can be opened after it, as when a restart is called off.
    func shutdownAll() async {
        workspaces = [:]
        await registry.shutdownAll()
    }

    // MARK: Parts

    private func show(_ card: Card, in scope: TerminalScope) {
        change(scope) { $0.card = card }
        if case .session(let id) = card { awaitsFocus = id }
    }

    /// Every change of what is seen goes through here, and lets go of what ended and is seen no more.
    private func change(
        _ scope: TerminalScope,
        _ body : (inout Workspace) -> Void
    ) {
        var workspace = workspaces[scope.threadID] ?? Workspace()
        body(&workspace)
        let ended = workspace.sessions.filter { $0.hasExited && !workspace.isSeen($0.id) }.map(\.id)
        ended.forEach { workspace.remove($0) }
        workspaces[scope.threadID] = workspace
        guard !ended.isEmpty else { return }

        Task { [registry] in
            for id in ended { await registry.removeAndTerminate(id: id) }
        }
    }

    private func makeSession(
        scope: TerminalScope,
        cwd  : URL,
        title: String?
    ) async -> any TerminalSessionProtocol {
        let session = await registry.createSession(scope: scope, options: TerminalLaunchOptions(cwd: cwd), title: title)
        let kept    = Set(await registry.allSessions().map(\.id))
        // The registry makes room by letting go of those that ended first, which show nothing from then on.
        for chat in workspaces.keys {
            for gone in workspaces[chat]?.sessions ?? [] where gone.hasExited && !kept.contains(gone.id) {
                workspaces[chat]?.remove(gone.id)
            }
        }
        guard kept.contains(session.id), !closedThreads.contains(scope.threadID) else {
            await registry.removeAndTerminate(id: session.id)
            return session
        }
        workspaces[scope.threadID, default: Workspace()].sessions.append(session)
        return session
    }

    /// Off the main thread: a folder can be on a disk that takes its time.
    @concurrent
    private nonisolated static func isFolder(_ url: URL) async -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
#endif
