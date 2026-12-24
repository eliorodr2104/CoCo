#if DEBUG && os(macOS)
import Foundation

/// One value of the filters.
nonisolated enum PrototypeFilterValue: Hashable, Identifiable, Sendable {

    case status(PrototypeFilter.Status)
    case provider(ModelProvider)
    case period(PrototypeFilter.Period)

    /// Values that are alternatives, under one title.
    struct Group: Identifiable, Sendable {

        let title : String
        let values: [PrototypeFilterValue]

        var id: String { title }
    }

    static let groups = [
        Group(title: "Status", values: PrototypeFilter.Status.allCases.map(Self.status)),
        Group(title: "Provider", values: PrototypeFilter.providers.map(Self.provider)),
        Group(title: "Last active", values: PrototypeFilter.Period.allCases.map(Self.period)),
    ]

    /// Those that are boxes. The last is a bar, for one at most.
    static let boxed = Array(groups.dropLast())

    var id: Self { self }

    var title: String {
        switch self {
            case .status(let status)    : status.title
            case .provider(let provider): provider.title
            case .period(let period)    : period.phrase
        }
    }

    /// The value beside `value` in its group, or at the same place in another. It stops at the ends, and starts from
    /// the first there is.
    static func next(
        to value: PrototypeFilterValue?,
        across  : Int,
        down    : Int
    ) -> PrototypeFilterValue? {
        guard let value, let group = groups.firstIndex(where: { $0.values.contains(value) }),
              let index = groups[group].values.firstIndex(of: value) else { return groups.first?.values.first }

        let values = groups[min(max(group + down, 0), groups.count - 1)].values
        return values[min(max(index + across, 0), values.count - 1)]
    }
}
#endif
