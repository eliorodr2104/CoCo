#if DEBUG && os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// Measured on what is drawn, since only that tells whether it looks centred.
@MainActor
@Suite("Words and figures without charts stand in the middle of the pane")
struct UsageHomeCenteringTests {

    /// What is drawn in a line, in points from the left of the pane. Figures are apart from each other, words are not.
    private typealias Line = [ClosedRange<CGFloat>]

    /// Too narrow for the heatmap, with it under the figures, and with it beside them.
    private static let widths: [CGFloat] = [400, 520, 1_000]
    /// Less than there is between two figures and more than between two words.
    private static let gap: CGFloat = 14

    private let greeting = UsageGreeting(isReturning: true, hasProject: true)

    private func lines(of view: some View, in sizes: [CGSize]) async throws -> [[Line]] {
        let windows = sizes.map { size in
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView          = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
            window.contentView?.layoutSubtreeIfNeeded()
            return window
        }
        defer { windows.forEach { $0.close() } }
        // The rows come in one after the other.
        try await Task.sleep(for: .seconds(1))

        return try windows.map { try lines(in: #require($0.contentView)) }
    }

    private func lines(in view: NSView) throws -> [Line] {
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / view.bounds.width
        let rows  = (0 ..< picture.pixelsHigh).map { y in
            (0 ..< picture.pixelsWide).filter { (picture.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.2 }
        }
        return rows.split(whereSeparator: \.isEmpty).map { rows in
            Set(rows.joined()).sorted().reduce(into: Line()) { line, x in
                let left = CGFloat(x) / scale, right = CGFloat(x + 1) / scale
                if let last = line.last, left - last.upperBound < Self.gap {
                    line[line.count - 1] = last.lowerBound ... right
                } else {
                    line.append(left ... right)
                }
            }
        }
    }

    /// How far from the middle of the pane the middle of `lines` is.
    private func offset(of lines: some Sequence<Line>, width: CGFloat) -> CGFloat {
        let parts = lines.joined()
        let left  = parts.map(\.lowerBound).min() ?? 0
        let right = parts.map(\.upperBound).max() ?? 0
        return abs(left + right - width) / 2
    }

    private func middle(of part: ClosedRange<CGFloat>) -> CGFloat {
        (part.lowerBound + part.upperBound) / 2
    }

    private func expectCentred(_ lines: [Line], figures: Int, width: CGFloat) throws {
        // The words may take a second line in a narrow pane.
        let words = figures == 0 ? lines : lines.dropLast(2)
        #expect(words.count >= 2)
        for line in words {
            #expect(offset(of: [line], width: width) <= 1.5)
        }
        guard figures > 0 else { return }

        let (numbers, units) = (lines[lines.count - 2], lines[lines.count - 1])
        try #require(numbers.count == figures && units.count == figures)
        // As far to the left as to the right, and one in the middle when there are three.
        for (unit, opposite) in zip(units, units.reversed()) {
            #expect(abs(middle(of: unit) + middle(of: opposite) - width) <= 3)
        }
        for (number, unit) in zip(numbers, units) {
            #expect(abs(middle(of: number) - middle(of: unit)) <= 1.5)
        }
    }

    @Test("With too few turns for the charts, whatever the figures", arguments: [nil, 1_250_000])
    func numbers(tokens: Int?) async throws {
        var day = UsageDay(day: UsageLedger.day(of: .now), provider: .codex, model: nil)
        day.turns       = 12
        day.inputTokens = tokens
        let tally = try #require(UsageTally(days: [day]))
        let view  = UsageHomeView(greeting: greeting, tally: tally, digest: nil)
        let drawn = try await lines(of: view, in: Self.widths.map { CGSize(width: $0, height: 400) })
        for (lines, width) in zip(drawn, Self.widths) {
            try expectCentred(lines, figures: tokens == nil ? 2 : 3, width: width)
        }
    }

    @Test("With no room for the charts, in height or in width")
    func compact() async throws {
        let digest = try #require(DebugSamples.usageDigest())
        let view   = UsageHomeView(greeting: greeting, tally: UsageTally(digest), digest: digest)
        let sizes  = Self.widths.map { CGSize(width: $0, height: 160) } + [CGSize(width: 400, height: 600)]
        for (lines, size) in zip(try await lines(of: view, in: sizes), sizes) {
            try expectCentred(lines, figures: 3, width: size.width)
        }
        let low = Self.widths.map { CGSize(width: $0, height: 100) }
        for (lines, size) in zip(try await lines(of: view, in: low), low) {
            try expectCentred(lines, figures: 0, width: size.width)
        }
    }

    @Test("With no history at all")
    func welcome() async throws {
        let view  = UsageWelcomeView(greeting: UsageGreeting(isReturning: false, hasProject: true))
        let drawn = try await lines(of: view, in: Self.widths.map { CGSize(width: $0, height: 400) })
        for (lines, width) in zip(drawn, Self.widths) {
            try expectCentred(lines, figures: 0, width: width)
        }
    }

    @Test("With the charts, all of it together is in the middle and the words start where the charts do")
    func full() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let saturday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12)))
        var days     = DebugSamples.usageDays(now: saturday, calendar: calendar)
        // Pin week 0's first day active so the pixel scanner sees column 0 instead of an alpha 0.07 empty cell.
        let thisWeek = try #require(calendar.dateInterval(of: .weekOfYear, for: calendar.startOfDay(for: saturday))?.start)
        let start    = try #require(calendar.date(byAdding: .weekOfYear, value: 1 - UsageDigest.weeks, to: thisWeek))
        for offset in 0 ..< 7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: start) {
                var entry = UsageDay(day: UsageLedger.day(of: day, in: calendar.timeZone), provider: .codex, model: "gpt-5.4")
                entry.turns = 4
                entry.inputTokens = 1_000
                days.append(entry)
            }
        }
        let digest = try #require(UsageDigest(days: days, now: saturday, calendar: calendar))
        let view   = UsageHomeView(greeting: greeting, tally: UsageTally(digest), digest: digest)
        let sizes  = [CGSize(width: 520, height: 600), CGSize(width: 1_000, height: 600)]
        for (lines, size) in zip(try await lines(of: view, in: sizes), sizes) {
            #expect(offset(of: lines, width: size.width) <= 4)
            let lefts = lines.compactMap(\.first?.lowerBound)
            #expect(try #require(lefts.max()) - #require(lefts.min()) <= 6)
        }
    }
}
#endif
