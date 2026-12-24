import Foundation

/// A model a CLIProxyAPI server offers.
nonisolated struct CLIProxyModel: Sendable, Hashable, Identifiable {

    let id: String

    /// The same model as the pickers know it. The server does not tell which efforts it takes.
    var info: ModelInfo {
        ModelInfo(id: id, efforts: [])
    }

    /// Reads the answer to `GET /v1/models`: each model once, in the order people read names. Nil when it is not one.
    static func list(from data: Data) -> [CLIProxyModel]? {
        struct Answer: Decodable {
            struct Entry: Decodable { let id: String }
            let data: [Entry]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }

        let ids = Set(answer.data.map { $0.id.trimmingCharacters(in: .whitespacesAndNewlines) }).subtracting([""])
        return ids
            .sorted { lhs, rhs in
                let order = lhs.localizedStandardCompare(rhs)
                return order == .orderedSame ? lhs < rhs : order == .orderedAscending
            }
            .map(CLIProxyModel.init)
    }
}
