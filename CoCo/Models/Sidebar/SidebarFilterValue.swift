import Foundation

/// One value of the filters.
nonisolated enum SidebarFilterValue: Hashable, Identifiable, Sendable {

    case status(SidebarFilter.Status)
    case provider(ModelProvider)
    case period(SidebarFilter.Period)

    /// Values that are alternatives, under one title.
    struct Group: Identifiable, Equatable, Sendable {

        let title: String
        /// As they are on screen, one row under the other.
        let rows : [[SidebarFilterValue]]

        var id: String { title }
    }

    /// Boxes in a row at most.
    static let columns = 4

    /// Only providers there are chats of: the others would find nothing. The last group is a bar, for one at most, and
    /// those before it are boxes.
    static func groups(providers: [ModelProvider]) -> [Group] {
        let boxes = stride(from: 0, to: providers.count, by: columns).map { start in
            providers[start...].prefix(columns).map(Self.provider)
        }
        return [Group(title: "Status", rows: [SidebarFilter.Status.allCases.map(Self.status)])]
            + (boxes.isEmpty ? [] : [Group(title: "Provider", rows: boxes)])
            + [Group(title: "Last active", rows: [SidebarFilter.Period.allCases.map(Self.period)])]
    }

    var id: Self { self }

    var title: String {
        switch self {
            case .status(let status)    : status.title
            case .provider(let provider): provider.title
            case .period(let period)    : period.phrase
        }
    }

    /// The value beside `value` in its row, or at the same place in another. It stops at the ends, and starts from the
    /// first there is.
    static func next(
        to value : SidebarFilterValue?,
        in groups: [Group],
        across   : Int,
        down     : Int
    ) -> SidebarFilterValue? {
        let rows = groups.flatMap(\.rows)
        guard let value, let row = rows.firstIndex(where: { $0.contains(value) }),
              let index = rows[row].firstIndex(of: value) else { return rows.first?.first }

        let values = rows[min(max(row + down, 0), rows.count - 1)]
        return values[min(max(index + across, 0), values.count - 1)]
    }
}
