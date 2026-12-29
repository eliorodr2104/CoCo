#if os(macOS)
import Foundation

/// Something the connection of an agent did, as one line of the pane tells it.
nonisolated struct ProviderRecentEvent: Sendable, Equatable, Identifiable {

    enum Tone: Sendable, Hashable {
        /// It was asked, and answered well.
        case success
        /// It was only sent, or ended as it should.
        case plain
        case attention
        case failure
    }

    let id    : UUID
    let words : String
    let symbol: String
    let tone  : Tone
    /// How long the answer took, when there was one.
    let duration : String?
    let timestamp: Date

    init(_ event: ProviderDiagnosticEvent) {
        id        = event.id
        timestamp = event.timestamp
        duration  = event.durationMs == nil ? nil : event.durationTitle
        tone      = switch event.outcome {
        case "ok", "ready":                                 .success
        case "sent", "closed", "cancelled":                 .plain
        case "asked", "skipped":                            .attention
        case let outcome where outcome.hasPrefix("ok_"):    .success
        case let outcome where outcome.hasPrefix("refused"): .attention
        default:                                            .failure
        }
        (words, symbol) = switch (event.kind, tone) {
        case ("initialize", .success):       ("Connected", "checkmark")
        case ("initialize", .plain):         ("Connecting", "bolt.horizontal.fill")
        case ("initialize", _):              ("Could not connect", "xmark")
        case ("session/new", .success):      ("Session started", "bubble.left.fill")
        case ("session/new", .plain):        ("Asked for a new session", "plus.bubble")
        case ("session/new", _):             ("Could not start a session", "exclamationmark.bubble.fill")
        case ("session/prompt", .success):   ("Message answered", "text.bubble.fill")
        case ("session/prompt", .plain):     ("Message sent", "paperplane.fill")
        case ("session/prompt", _):          ("Message not answered", "exclamationmark.bubble.fill")
        case ("session/cancel", _):          ("Asked to stop", "stop.fill")
        case ("eof", _):                     ("Connection closed", "powerplug.fill")
        case ("session/request_permission", _) where event.outcome == "asked":
            ("Asked for your permission", "hand.raised.fill")
        case ("session/request_permission", .attention):
            ("Permission request refused", "hand.raised.fill")
        case (let kind, _) where kind.hasPrefix("unreadable line"):
            ("Skipped an unreadable reply", "questionmark")
        case (_, .success):                  (event.title, "checkmark")
        case (_, .plain):                    (event.title, "arrow.up")
        default:                             ("\(event.title): \(event.outcomeTitle.lowercased())", "exclamationmark")
        }
    }

    /// Newest first, however they were handed over. Of two of the same moment the one that came first stays first.
    static func list(of events: [ProviderDiagnosticEvent]) -> [ProviderRecentEvent] {
        events.map(ProviderRecentEvent.init).sorted { $0.timestamp > $1.timestamp }
    }

    /// The time of day, as the person's clock tells it.
    func time(
        locale  : Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        timestamp.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))
    }
}
#endif
