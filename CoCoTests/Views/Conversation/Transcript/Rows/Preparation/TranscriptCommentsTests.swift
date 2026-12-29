#if os(macOS)
import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import CoCo

/// What a message shows of the comments that went with it.
@MainActor
@Suite("Comments in a message")
struct TranscriptCommentsTests {

    nonisolated private static let code = """
        let sum = items.map(\\.price).reduce(0, +) // All of them
        let tax = sum * rate / 100

        if sum > 1_000 {
            return sum
        }
        return sum + tax
    """

    nonisolated private static func comment(
        _ code    : String = code,
        lines     : ClosedRange<Int> = 12...18,
        isOutdated: Bool = false,
        note      : String? = "Why **twice**?"
    ) -> MessageQuote {
        MessageQuote(
            id  : UUID(),
            on  : code,
            at  : CodeAnchor(path: "Sources/App/Total.swift", lines: lines, baseHash: "", isOutdated: isOutdated),
            note: note
        )
    }

    private func excerpt(of quotes: [MessageQuote], at index: Int = 0, width: CGFloat = 400) -> NSAttributedString {
        RowPreparation.quoteExcerpts(quotes, width: width, style: .actualSize)[index].text
    }

    private func color(of words: String, in text: NSAttributedString) -> NSColor? {
        text.attribute(.foregroundColor, at: (text.string as NSString).range(of: words).location, effectiveRange: nil) as? NSColor
    }

    @Test("It has the file's icon, its place in the project, the lines, and the first of those in their colors")
    func showsItsLines() throws {
        let text  = excerpt(of: [Self.comment()])
        let lines = text.string.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(lines == [
            "\u{FFFC} App/Total.swift  12–18",
            "let sum = items.map(\\.price).reduce(0, +) // All of them",
            "let tax = sum * rate / 100",
            "",
            "if sum > 1_000 {",
            "    return sum …",
        ])
        #expect((text.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment)?.image != nil)
        #expect(color(of: "let sum", in: text) == TranscriptColors.quotedSyntax(.keyword, in: .graphite))
        #expect(color(of: "// All", in: text) == TranscriptColors.quotedSyntax(.comment, in: .graphite))
        #expect(color(of: "1_000", in: text) == TranscriptColors.quotedSyntax(.number, in: .graphite))
        #expect(color(of: "App/Total.swift", in: text) == .labelColor)
        let font = text.attribute(.font, at: (text.string as NSString).range(of: "let tax").location, effectiveRange: nil) as? NSFont
        #expect(font?.isFixedPitch == true)
    }

    @Test("Several keep to two lines each, and have the marks the agent answers with")
    func showsMarks() {
        let quotes = [Self.comment(), Self.comment("return sum", lines: 4...4)]
        let marks  = CommentMark.marks(of: quotes)
        #expect(excerpt(of: quotes).string == "\u{FFFC} App/Total.swift  12–18  #\(marks[quotes[0].id] ?? "")\nlet sum = items.map(\\.price).reduce(0, +) // All of them\nlet tax = sum * rate / 100 …")
        #expect(excerpt(of: quotes, at: 1).string == "\u{FFFC} App/Total.swift  4  #\(marks[quotes[1].id] ?? "")\nreturn sum")
        #expect(!excerpt(of: [quotes[0]]).string.contains("#"))
    }

    @Test("An empty line has nothing but its place, and lines that are gone since say so")
    func showsLess() {
        #expect(excerpt(of: [Self.comment(" \n\t", lines: 3...4)]).string == "\u{FFFC} App/Total.swift  3–4")
        #expect(excerpt(of: [Self.comment("a", lines: 3...3, isOutdated: true)]).string == "\u{FFFC} App/Total.swift  3  outdated\na")
    }

    @Test("In a narrow bubble the folder gives way, and then the name, but never the lines nor the mark")
    func isNarrow() {
        let quotes = [Self.comment(lines: 128...131), Self.comment()]
        let whole  = excerpt(of: [quotes[0]]).attributedSubstring(from: NSRange(location: 0, length: 25)).size().width
        #expect(excerpt(of: [quotes[0]], width: whole + 20).string.hasPrefix("\u{FFFC} App/Total.swift  128–131\n"))
        #expect(excerpt(of: [quotes[0]], width: whole - 10).string.hasPrefix("\u{FFFC} Total.swift  128–131\n"))
        let style = excerpt(of: quotes, width: 60).attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        #expect(style?.lineBreakMode == .byTruncatingMiddle)
    }

    @Test("Its words and its code stand out from the person's bubble in every theme", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        func resolved(_ color: NSColor) -> Color.Resolved { Color(nsColor: color).resolve(in: environment) }
        let ground = resolved(TranscriptColors.quoteSurface).over(resolved(TranscriptColors.userBubble(theme)))
        let words  = [TranscriptColors.quoteText, .labelColor] + CodeToken.Kind.allCases.map { TranscriptColors.quotedSyntax($0, in: theme) }
        let ratios = words.map { resolved($0).over(ground).contrast(with: ground) }
        #expect(ratios.allSatisfy { $0 >= 4.5 }, "\(ratios)")
    }

    @Test("Its colors are worked out off the main thread, where rows are prepared, without waiting for it")
    func colorsOffMain() async throws {
        let isDone = Mutex(false)
        // Not awaited: one that waits for the main thread never ends.
        Task.detached {
            _ = TranscriptColors.onBubble(TranscriptColors.syntax(.keyword), in: .nord)
            isDone.withLock { $0 = true }
        }
        let end = ContinuousClock.now + .seconds(5)
        while !isDone.withLock({ $0 }), .now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isDone.withLock { $0 })
    }

    @Test("Lines go as far to the left as they do together, tabs and all", arguments: [
        ("\t\ta\n\t\t\tb", ["a", "    b"]),
        ("\n\n  a\n\n  b\n", ["a", "", "b"]),
        ("    a\n  b", ["  a", "b"]),
        ("a\r\nb", ["a", "b"]),
        ("", []),
    ])
    func dedents(code: String, lines: [String]) {
        #expect(RowPreparation.shownLines(of: code, upTo: 5) == lines)
    }

    @Test("Its place in the bubble is measured as it is drawn: no line is broken, and none is cut that has room")
    func measures() async throws {
        for (quotes, width) in [([Self.comment()], 800), ([Self.comment()], 260), ([Self.comment(), Self.comment(note: nil)], 420)] as [([MessageQuote], CGFloat)] {
            let item   = TranscriptItem(id: .message(UUID()), kind: .personMessage(text: "", delivery: .completed, badge: nil), date: .now, authorID: nil, continuesGroup: true, quotes: quotes)
            let result = await RowPreparation.prepare(
                [item], assistantName: "CoCo", width: width, style: .actualSize, cache: LayoutMeasurementCache(), pipeline: MarkdownContent()
            )
            let row    = try #require(result.rows.first)
            let stacks = TranscriptRowView.quoteStacks(of: row, style: .actualSize)
            #expect(row.geometry.quotes.count == quotes.count)
            for (stack, place) in zip(stacks, row.geometry.quotes) {
                let (storage, manager, container) = stack.text
                manager.ensureLayout(for: container)
                let used = manager.usedRect(for: container)
                #expect(used.height.rounded(.up) + RowQuote.codeGap == place.text.height)
                #expect(used.width <= place.text.width)
                var count = 0
                manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, _, _ in count += 1 }
                #expect(count == storage.string.split(separator: "\n", omittingEmptySubsequences: false).count)
                #expect(row.geometry.surface.contains(place.band))
            }
        }
    }

    @Test("VoiceOver says what is commented on, and what a click on it shows")
    func words() {
        let quotes = [Self.comment(), MessageQuote(messageID: UUID(), authorID: nil, text: "a")]
        let item   = TranscriptItem(id: .message(UUID()), kind: .personMessage(text: "And this", delivery: .completed, badge: nil), date: .now, authorID: nil, continuesGroup: true, quotes: quotes)
        #expect(TranscriptWording.accessibilityLabel(for: item, assistantName: "CoCo", content: "And this")
            == "You, commenting on Total.swift, lines 12-18, Why **twice**?, quoting a, And this")
        #expect(TranscriptWording.action(.openQuote(index: 0), in: PreparedText(), quotes: quotes) == "Show Total.swift, lines 12-18")
        #expect(TranscriptWording.action(.openQuote(index: 1), in: PreparedText(), quotes: quotes) == "Go to quoted message 2")
    }
}
#endif
