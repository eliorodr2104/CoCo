#if os(macOS)
import AppKit
import Testing
@testable import CoCo

nonisolated struct RowGeometryTests {

    /// A row with what its blocks measure, which is the same at every width here, or all the room they have.
    struct Sample: Sendable, CustomTestStringConvertible {

        let testDescription: String
        let kind           : TranscriptItem.Kind
        var blocks         : [PreparedBlock.Kind] = [.text]
        var sizes          = [CGSize(width: 61, height: 17)]
        var quotes         : [RowQuote.Size] = []
        var isCut          = false

        func geometry(rowWidth: CGFloat) -> RowGeometry {
            var style = TranscriptStyle()
            style.showsAuthors = true
            let sizes = isCut ? blocks.map {
                CGSize(width: RowGeometry.textWidthLimit(for: $0, in: kind, rowWidth: rowWidth, style: style), height: 17)
            } : sizes
            return RowGeometry(
                item               : TranscriptItem(id: .message(UUID()), kind: kind, date: .now, authorID: nil, continuesGroup: false),
                rowWidth           : rowWidth,
                style              : style,
                blocks             : blocks,
                sizes              : sizes,
                quotes             : quotes,
                interactionSize    : CGSize(width: 0, height: 120),
                errorSuggestionSize: CGSize(width: 0, height: 64)
            )
        }
    }

    private static let code  = PreparedBlock.Kind.code(language: "swift", isComplete: true)
    private static let table = PreparedBlock.Kind.table(.init(alignments: [.leading, .trailing]))
    private static let quote = RowQuote.Size(text: CGSize(width: 90, height: 30), width: 200, note: CGSize(width: 50, height: 17))

    private static func message(_ text: String) -> TranscriptItem.Kind { .personMessage(text: text, delivery: .savedLocally, badge: nil) }

    private static let samples = [
        Sample(testDescription: "a short message", kind: message("Hello")),
        // As wide as it may be at 420 points, but only by its words.
        Sample(testDescription: "a short message in full lines", kind: message("Hello"), sizes: [CGSize(width: 258, height: 34)]),
        Sample(testDescription: "a long message", kind: message("One\n\nTwo")),
        Sample(testDescription: "a message with quotes", kind: message("Hello"), quotes: [quote, quote]),
        Sample(
            testDescription: "a message with code",
            kind           : message("Hello"),
            blocks         : [.text, code],
            sizes          : [CGSize(width: 61, height: 17), CGSize(width: 900, height: 30)]
        ),
        Sample(
            testDescription: "a reply",
            kind           : .assistantReply(text: "Hello", isInterrupted: false),
            blocks         : [.heading(level: 1), .text, code, table, .rule, .quote],
            sizes          : [20, 61, 900, 300, 0, 40].map { CGSize(width: $0, height: 17) },
            quotes         : [quote]
        ),
        Sample(
            testDescription: "a tool line",
            kind           : .toolRun(steps: [], isExpanded: true, ending: .completed, duration: 3),
            blocks         : [
                .toolSummary, .toolStep(index: 0), .toolCommand(index: 0), .toolHeader(index: 0), .toolOutput(index: 0),
                .git(index: 0), .toolFooter(index: 0), .toolActions(index: 0),
            ],
            sizes          : Array(repeating: CGSize(width: 61, height: 17), count: 8)
        ),
        Sample(
            testDescription: "a tool line that is cut",
            kind           : .toolRun(steps: [], isExpanded: true, ending: .completed, duration: 3),
            blocks         : [.toolSummary, .toolStep(index: 0), .toolHeader(index: 0), .git(index: 0), .toolFooter(index: 0)],
            isCut          : true
        ),
        Sample(
            testDescription: "a plan",
            kind           : .plan([PlanStep("Read it", detail: "All of it")], open: [0]),
            blocks         : [.planHeader, .planStep(index: 0, isOpen: true), .planDetail(index: 0)],
            sizes          : Array(repeating: CGSize(width: 61, height: 17), count: 3)
        ),
        Sample(
            testDescription: "a failure",
            kind           : .executionFailed(reason: "Signed out", suggestions: [TerminalCommandSuggestion(label: "Sign in", command: "codex login")])
        ),
        Sample(
            testDescription: "a request",
            kind           : .agentInteraction(AgentInteraction(kind: .question(
                prompt: "Which one?", detail: nil, options: [.init(id: "a", label: "First")], allowsMultipleSelection: false, allowsOther: true
            ))),
            blocks         : [],
            sizes          : []
        ),
        Sample(testDescription: "a day", kind: .daySeparator(label: "Today")),
        Sample(testDescription: "a notice", kind: .notice("Stopped"), blocks: [.notice(isChange: false)]),
        Sample(testDescription: "another agent", kind: .providerChanged(ProviderHandoff(from: .codex, to: .claudeCode, model: "Opus"))),
    ]

    @Test(
        "Shown at another width, a row is placed as one made for it, with its words in the lines they had",
        arguments: samples, [[500, 420], [420, 500], [500, 433], [433, 500], [434, 433]] as [[CGFloat]]
    )
    func isPlacedAsMade(sample: Sample, widths: [CGFloat]) {
        let made  = sample.geometry(rowWidth: widths[0])
        let there = sample.geometry(rowWidth: widths[1])
        let words = sample.blocks.map { PreparedBlock(kind: $0) }
        let shown = RowGeometry(made, wider: widths[1] - widths[0], of: sample.kind, blocks: words)

        #expect(shown.rowWidth == there.rowWidth)
        #expect(shown.height == there.height)
        #expect(shown.header == there.header)
        #expect(shown.footer == there.footer)
        #expect(shown.avatar == there.avatar)
        #expect(shown.surface == there.surface)
        #expect(shown.interactionCard == there.interactionCard)
        #expect(shown.errorSuggestions == there.errorSuggestions)
        #expect(shown.text == there.text)
        #expect(shown.blocks == there.blocks)
        #expect(shown.badge == there.badge)
        #expect(shown.quotes == there.quotes)
        #expect(shown.blockTexts.map(\.origin) == there.blockTexts.map(\.origin))
        for (index, block) in words.enumerated() {
            #expect(shown.blockTexts[index].width == (block.isCut || block.kind == Self.table ? there : made).blockTexts[index].width)
        }
    }
}
#endif
