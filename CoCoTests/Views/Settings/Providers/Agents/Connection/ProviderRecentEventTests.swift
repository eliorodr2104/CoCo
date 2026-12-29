#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@Suite("Provider recent event")
struct ProviderRecentEventTests {

    private func event(
        _ kind      : String,
        _ outcome   : String,
        at seconds  : TimeInterval = 0,
        milliseconds: Double? = nil
    ) -> ProviderDiagnosticEvent {
        ProviderDiagnosticEvent(
            timestamp : Date(timeIntervalSince1970: 1_750_000_000 + seconds),
            provider  : .codex,
            phase     : .request,
            direction : .incoming,
            kind      : kind,
            durationMs: milliseconds,
            outcome   : outcome
        )
    }

    @Test("Each says in plain words what it was and how it went", arguments: [
        ("initialize", "sent", "Connecting", .plain),
        ("initialize", "ok", "Connected", .success),
        ("initialize", "failed", "Could not connect", .failure),
        ("session/new", "ok", "Session started", .success),
        ("session/new", "invalid_response", "Could not start a session", .failure),
        ("session/prompt", "sent", "Message sent", .plain),
        ("session/prompt", "ok", "Message answered", .success),
        ("session/request_permission", "asked", "Asked for your permission", .attention),
        ("session/request_permission", "refused: no turn", "Permission request refused", .attention),
        ("unreadable line (482 bytes)", "skipped", "Skipped an unreadable reply", .attention),
        ("eof", "closed", "Connection closed", .plain),
        ("session/set_mode", "sent", "Set mode", .plain),
        ("session/set_mode", "timed_out", "Set mode: timed out", .failure),
    ] as [(String, String, String, ProviderRecentEvent.Tone)])
    func words(kind: String, outcome: String, words: String, tone: ProviderRecentEvent.Tone) {
        let shown = ProviderRecentEvent(event(kind, outcome))
        #expect(shown.words == words)
        #expect(shown.tone == tone)
        #expect(!shown.words.contains("—"))
        #expect(NSImage(systemSymbolName: shown.symbol, accessibilityDescription: nil) != nil, "\(shown.symbol)")
    }

    @Test("No two kinds that went well look the same")
    func symbols() {
        let symbols = [("initialize", "ok"), ("session/new", "ok"), ("session/prompt", "ok"), ("session/prompt", "sent"), ("eof", "closed")]
            .map { ProviderRecentEvent(event($0.0, $0.1)).symbol }
        #expect(Set(symbols).count == symbols.count)
    }

    @Test("The newest is first, in whatever order they come")
    func order() {
        let events = [event("eof", "closed", at: 5), event("initialize", "ok", at: 1), event("session/new", "ok", at: 9)]
        #expect(ProviderRecentEvent.list(of: events).map(\.words) == ["Session started", "Connection closed", "Connected"])
        #expect(ProviderRecentEvent.list(of: []).isEmpty)
    }

    @Test("The time is of the person's clock, and only an answer took some")
    func times() throws {
        let shown = ProviderRecentEvent(event("initialize", "ok", milliseconds: 214))
        let zone  = try #require(TimeZone(identifier: "UTC"))
        #expect(shown.time(locale: Locale(identifier: "de_DE"), timeZone: zone) == "15:06")
        #expect(shown.time(locale: Locale(identifier: "en_US"), timeZone: zone).hasPrefix("3:06"))
        #expect(shown.duration == "214 ms")
        #expect(ProviderRecentEvent(event("initialize", "sent")).duration == nil)
    }
}
#endif
