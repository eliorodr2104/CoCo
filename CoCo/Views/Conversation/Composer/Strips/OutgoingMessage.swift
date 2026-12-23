import Foundation

/// A message waiting above the composer, as its row shows it.
nonisolated struct OutgoingMessage: Equatable, Sendable, Identifiable {

    let id       : UUID
    let text     : String
    /// Goes before everything queued.
    let isSteered: Bool
    /// How many quotes go with it.
    let quotes   : Int

    init(
        _ draft  : QueuedDraft,
        isSteered: Bool
    ) {
        id             = draft.id
        text           = draft.stripExcerpt
        self.isSteered = isSteered
        quotes         = draft.quotes.count
    }

    var title: String {
        isSteered ? "Steer" : "Queued"
    }
}
