#if DEBUG && os(macOS)
import AppKit
import SwiftUI

/// The made-up data behind the Debug menu. It is worked out on the spot and never written anywhere.
enum DebugSamples {

    static let queue = [
        QueuedDraft(text: "Then run the linter and fix what it finds"),
        QueuedDraft(text: "Write the release notes from the diff"),
        QueuedDraft(text: "Check that the migration still opens stores from the last two versions"),
    ]

    /// Another message each time: the glass takes each one in once.
    static var steered: [QueuedDraft] {
        [QueuedDraft(text: "Keep the public API as it is")]
    }

    static let quotes = [
        MessageQuote(
            messageID: UUID(),
            authorID : UUID(),
            text     : "The token store keeps one entry per account and never evicts.",
            note     : "Is that safe with a thousand accounts?"
        ),
        MessageQuote(
            messageID: UUID(),
            authorID : nil,
            text     : "Keep the public API as it is.",
            note     : "This still holds, whatever we do to the store"
        ),
        MessageQuote(
            messageID: UUID(),
            authorID : UUID(),
            text     : "tokens.removeValue(forKey: account.id)\nawait refresh(account)"
        ),
    ]

    /// Another one each time, as a passage just selected is.
    static var quote: MessageQuote {
        MessageQuote(
            messageID: UUID(),
            authorID : UUID(),
            text     : "Expired tokens are dropped the next time they are asked for, not when they expire."
        )
    }

    /// A new one each time: a failure is proposed once.
    static func failure() -> MessageQuote {
        MessageQuote(
            messageID: UUID(),
            authorID : UUID(),
            text     : "git push origin main\nExit code 1\nerror: failed to push some refs to 'github.com:sample/tokens.git'",
            kind     : .failure(title: "git push origin main", exitCode: 1),
            note     : ToolFailure.request
        )
    }

    static let thread = SidebarThread(title: "Sample chat", lastMessageAt: .now, status: .finished)

    // MARK: - Usage

    static func usageDigest(now: Date = .now, calendar: Calendar = .current) -> UsageDigest? {
        UsageDigest(days: usageDays(now: now, calendar: calendar), now: now, calendar: calendar)
    }

    /// Twenty-six weeks of three agents: busier on weekdays, picking up over time.
    static func usageDays(now: Date = .now, calendar: Calendar = .current) -> [UsageDay] {
        let agents: [(provider: ModelProvider, model: String, share: Double)] = [
            (.claudeCode, "claude-opus-5-5", 7),
            (.codex, "gpt-5.4", 4),
            (.claudeCode, "claude-haiku-5-5", 2.4),
            (.gemini, "gemini-2.5-pro", 1),
        ]
        var random = Generator()
        var days: [UsageDay] = []
        for ago in 0 ..< UsageDigest.weeks * 7 {
            guard let date = calendar.date(byAdding: .day, value: -ago, to: now) else { continue }

            let pace = (calendar.isDateInWeekend(date) ? 0.25 : 1) * (1.2 - Double(ago) / 260)
            guard Double.random(in: 0 ... 1, using: &random) < 0.35 + 0.6 * pace else { continue }

            for agent in agents {
                let turns = Int(agent.share * pace * Double.random(in: 0 ... 2, using: &random))
                guard turns > 0 else { continue }

                var day = UsageDay(day: UsageLedger.day(of: date), provider: agent.provider, model: agent.model)
                day.turns           = turns
                day.turnsWithTokens = turns
                day.inputTokens     = turns * 3_400
                day.outputTokens    = turns * 620
                days.append(day)
            }
        }
        return days
    }

    static func codexLimits(now: Date = .now) -> ProviderLimits? {
        func window(_ percent: Double, minutes: Double, resetsIn seconds: Double) -> JSONValue {
            .object([
                "usedPercent"       : .number(percent),
                "windowDurationMins": .number(minutes),
                "resetsAt"          : .number(now.timeIntervalSince1970 + seconds),
            ])
        }
        return ProviderLimits(
            codexResult: .object([
                "rateLimits": .object([
                    "primary"  : window(38, minutes: 300, resetsIn: 7_200),
                    "secondary": window(61, minutes: 10_080, resetsIn: 260_000),
                ]),
            ]),
            readAt: now
        )
    }

    // MARK: - Attachments

    static func attachments() -> [(attachment: MessageAttachment, preview: AttachmentPreview)] {
        let code = """
        struct TokenStore: Sendable {
            // One entry per account.
            private var tokens: [Account.ID: Token] = [:]
        """
        let look = AttachmentPreviewReader.lines(in: Data(code.utf8), language: "swift")
        return [
            sample("Harbour at dusk.png", .png, 2_480_000, picture().map { .picture($0) }),
            sample("TokenStore.swift", .text, 3_120, look.map { .text($0) }),
            sample("Quarterly report, final version.pdf", .pdf, 248_000, page().map { .page($0) }),
            sample("archive.zip", .text, 18_400_000, nil),
        ]
    }

    private static func sample(
        _ name : String,
        _ kind : AttachmentKind,
        _ bytes: Int,
        _ look : AttachmentPreview.Look?
    ) -> (attachment: MessageAttachment, preview: AttachmentPreview) {
        let attachment = MessageAttachment(name: name, kind: kind, byteCount: bytes, file: "sample-\(name)")
        let plain      = AttachmentPreview(attachment)
        return (attachment, AttachmentPreview(look: look ?? .icon, type: plain.type, size: plain.size))
    }

    private static func picture() -> CGImage? {
        drawing(
            Canvas { context, size in
                let sky = Gradient(colors: [.indigo, .pink, .orange])
                context.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.7))
                )
                context.fill(Path(ellipseIn: CGRect(x: 88, y: 62, width: 34, height: 34)), with: .color(.yellow))
                context.fill(Path(CGRect(x: 0, y: 84, width: size.width, height: 36)), with: .color(.blue.mix(with: .black, by: 0.5)))
            }
            .frame(width: 160, height: 120)
        )
    }

    private static func page() -> CGImage? {
        drawing(
            VStack(alignment: .leading, spacing: 5) {
                Rectangle().fill(.black.opacity(0.75)).frame(width: 44, height: 6)
                ForEach(0 ..< 9) { line in
                    Rectangle().fill(.black.opacity(0.22)).frame(width: line % 4 == 3 ? 36 : 66, height: 2.5)
                }
            }
            .frame(width: 84, height: 112)
            .background(.white)
        )
    }

    private static func drawing(_ view: some View) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.cgImage
    }

    /// The same history each time (xorshift).
    private struct Generator: RandomNumberGenerator {

        private var state: UInt64 = 625_341_585

        mutating func next() -> UInt64 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return state
        }
    }
}
#endif
