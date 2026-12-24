#if DEBUG && os(macOS)
import AppKit
import Observation

/// Made-up projects, what happens in them, and what the sidebar makes of it.
@Observable
@MainActor
final class PrototypeSidebarModel {

    private(set) var projects: [PrototypeProject] {
        didSet { list() }
    }
    /// The whole list, made once for each change and not in a view's body.
    private(set) var rows  : [PrototypeRow] = []
    private(set) var lights: [PrototypeLight] = []
    private(set) var selectedID: UUID?
    /// The chat under the pointer.
    private(set) var hoveredID : UUID?
    /// Chats that wait for the person and that the filter would leave out.
    private(set) var hiddenWaiting: [UUID] = []

    var filter = PrototypeFilter() {
        didSet {
            if filter != oldValue {
                revealed = []
                list()
            }
        }
    }
    /// The value of the filters under the pointer, or where the arrows are.
    private(set) var highlighted: PrototypeFilterValue?
    /// What the filter would be with a click on it.
    private(set) var preview: PrototypeFilter?

    /// The filters are on screen, or on their way there or back.
    var showsFilters  = false
    var isFilterOpen  = false
    /// The room the sidebar keeps for the toolbar, in the window.
    var toolbarSlot : CGRect = .zero

    var theme  = CoCoTheme.graphite
    var isDark = true {
        didSet { applyAppearance() }
    }
    var staysStill = false

    @ObservationIgnored
    var onAppearance: (NSAppearance.Name) -> Void = { _ in }

    /// The part of the list on screen, so that what the menu makes happen is seen.
    @ObservationIgnored
    var visible: ClosedRange<CGFloat> = 0 ... 600

    private var revealed: Set<UUID> = []

    private let now: Date

    init(
        projects: [PrototypeProject]? = nil,
        now     : Date = .now
    ) {
        self.now      = now
        self.projects = projects ?? PrototypeSamples.projects(now: now)
        selectedID    = self.projects.first?.chats.dropFirst(2).first?.id
        list()
    }

    var chatCount: Int {
        projects.reduce(0) { $0 + $1.chats.count }
    }

    var shownCount: Int {
        count(filter)
    }

    func count(_ filter: PrototypeFilter) -> Int {
        projects.reduce(0) { $0 + $1.chats.count { filter.matches($0, now: now) } }
    }

    /// Fades the chats that a click on `value` would take away. Nothing in the list moves.
    func highlight(_ value: PrototypeFilterValue?) {
        highlighted = value
        preview     = value.map(filter.toggling)
    }

    func highlight(
        _ value : PrototypeFilterValue,
        isInside: Bool
    ) {
        if isInside {
            highlight(value)
        } else if highlighted == value {
            highlight(nil)
        }
    }

    /// The highlight stays, and fades nothing until it moves: it would show the way back at once.
    func choose(_ value: PrototypeFilterValue) {
        filter  = filter.toggling(value)
        preview = nil
    }

    /// Without its values. What is searched for has its own way out.
    func clear() {
        filter  = PrototypeFilter(query: filter.query)
        preview = nil
    }

    func applyAppearance() {
        onAppearance(isDark ? .darkAqua : .aqua)
    }

    /// Faded while a value that would leave it out is highlighted.
    func isDimmed(_ chat: PrototypeChat) -> Bool {
        preview.map { !$0.matches(chat, now: now) } ?? false
    }

    private func list() {
        rows = PrototypeRow.rows(of: projects, filter: filter, alwaysShowing: revealed, now: now)
        hiddenWaiting = projects.lazy.flatMap(\.chats)
            .filter { [self] in $0.thread.status == .waiting && !filter.matches($0, now: now) && !revealed.contains($0.id) }
            .map(\.id)
    }

    // MARK: What the person does

    func select(_ id: UUID) {
        selectedID = id
        change(id) { $0.hasUnreadReply = false }
    }

    func hover(
        _ id    : UUID,
        isInside: Bool
    ) {
        if isInside {
            hoveredID = id
        } else if hoveredID == id {
            hoveredID = nil
        }
    }

    func toggle(_ projectID: UUID) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else { return }

        projects[index].isExpanded.toggle()
    }

    /// Brings the chats that wait back among the others, whatever the filter says.
    func revealWaiting() {
        revealed.formUnion(hiddenWaiting)
        list()
    }

    // MARK: What happens

    func start(_ id: UUID? = nil) {
        guard let id = id ?? pick(where: { !$0.matters }) else { return }

        change(id) { $0.status = .working }
        shine(on: id, .toChat)
    }

    func reply(_ id: UUID? = nil) {
        guard let id = id ?? pick(where: { $0.thread.status == .working }) else { return }

        change(id) { thread in
            thread.status         = .finished
            thread.hasUnreadReply = id != selectedID
        }
        shine(on: id, .toProject)
    }

    func ask(_ id: UUID? = nil) {
        guard let id = id ?? pick(where: { $0.thread.status == .working }) else { return }

        change(id) { $0.status = .waiting }
        shine(on: id, .toProject, isWarm: true)
    }

    func fail(_ id: UUID? = nil) {
        guard let id = id ?? pick(where: { $0.thread.status == .working }) else { return }

        change(id) { $0.status = .error }
    }

    /// Two turns in each project at once, many more than the light there is for them.
    func storm() {
        for project in projects {
            for chat in project.chats.filter({ !$0.matters }).prefix(2) {
                start(chat.id)
            }
        }
    }

    func finish(_ lightID: UUID) {
        lights.removeAll { $0.id == lightID }
    }

    private func change(
        _ id    : UUID,
        _ mutate: (inout SidebarThread) -> Void
    ) {
        for project in projects.indices {
            guard let chat = projects[project].chats.firstIndex(where: { $0.id == id }) else { continue }

            mutate(&projects[project].chats[chat].thread)
            return
        }
    }

    private func shine(
        on id : UUID,
        _ way : PrototypeLight.Way,
        isWarm: Bool = false
    ) {
        guard !staysStill, !MotionPreferences.reducesMotion,
              let project = projects.first(where: { $0.chats.contains { $0.id == id } }),
              PrototypeLightBudget.admits(project.id, among: lights),
              rows.contains(where: { $0.id == project.id }) else { return }

        lights.append(PrototypeLight(
            id       : UUID(),
            projectID: project.id,
            chatID   : rows.contains { $0.id == id } ? id : nil,
            way      : way,
            isWarm   : isWarm
        ))
    }

    /// A chat on screen when there is one, or any.
    private func pick(where isRight: (PrototypeChat) -> Bool) -> UUID? {
        let seen = rows.filter { visible.contains($0.anchorY) }.compactMap { row -> UUID? in
            guard case .chat(let chat, _) = row.content, isRight(chat) else { return nil }
            return chat.id
        }
        return seen.randomElement() ?? projects.lazy.flatMap(\.chats).first(where: isRight)?.id
    }
}
#endif
