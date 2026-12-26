#if DEBUG && os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Rows of the dashboard a pane has room for")
struct UsageHomeLayoutTests {

    private typealias Row = UsageHomeLayout.Row

    private func layout(_ height: CGFloat, width: CGFloat = 1_000, lowest: Row = .details) -> UsageHomeLayout {
        UsageHomeLayout(fitting: CGSize(width: width, height: height), lowest: lowest)
    }

    @Test("They go from the bottom up as the pane gets shorter, and come back the same way", arguments: [1_000, 500] as [CGFloat])
    func goesInOrder(width: CGFloat) {
        let shrinking = stride(from: 700, through: 0, by: -1).map { layout($0, width: width).last }
        let growing   = stride(from: 0, through: 700, by: 1).map { layout($0, width: width).last }
        let steps     = shrinking.reduce(into: [Row?]()) { if $0.last != $1 { $0.append($1) } }
        #expect(steps == [.details, .heatmap, .numbers, .greeting, nil])
        #expect(growing == shrinking.reversed())
    }

    @Test("All that shows is in the pane, in the middle of it", arguments: [1_000, 500] as [CGFloat])
    func fits(width: CGFloat) throws {
        for height in stride(from: 80, through: 700, by: 7) as StrideThrough<CGFloat> {
            let layout = layout(height, width: width)
            let shown  = Row.allCases.filter(layout.shows)
            let first  = try #require(shown.first)
            let last   = try #require(shown.last)
            let origin = (height - layout.size.height) / 2
            let top    = origin + layout.top(of: first)
            let bottom = origin + layout.top(of: last) + UsageHomeLayout.height(of: last)
            #expect(first == .greeting && top >= 11 && bottom <= height - 11)
            #expect(abs(top - (height - bottom)) <= 1)
            for (upper, lower) in zip(shown, shown.dropFirst()) {
                #expect(layout.top(of: upper) + UsageHomeLayout.height(of: upper) < layout.top(of: lower))
            }
        }
    }

    @Test("A row that goes stays where it was, but for a little sinking")
    func sinksInPlace() {
        #expect(layout(300).top(of: .details) - layout(700).top(of: .details) == 10)
        #expect(layout(160).top(of: .heatmap) - layout(300).top(of: .heatmap) == 10)
    }

    @Test("The figures are told once: beside the heatmap, or under the greeting")
    func tellsFiguresOnce() {
        #expect(!layout(700).shows(.numbers) && layout(700).shows(.heatmap))
        #expect(layout(160).shows(.numbers) && !layout(160).shows(.heatmap))
        #expect(layout(700, width: 500).shows(.numbers))
        // Too narrow for the heatmap, and too few turns for one.
        #expect(layout(700, width: 400).last == .numbers)
        #expect(layout(700, lowest: .numbers).last == .numbers)
    }

    @Test("It is text alone exactly when no chart shows, whatever took them away", arguments: [300, 463, 464, 687, 688, 1_000] as [CGFloat])
    func isTextOnly(width: CGFloat) {
        for lowest in [Row.numbers, .heatmap, .details] {
            for height in stride(from: 0, through: 700, by: 5) as StrideThrough<CGFloat> {
                let layout = layout(height, width: width, lowest: lowest)
                #expect(layout.isTextOnly == !(layout.shows(.heatmap) || layout.shows(.details)))
            }
        }
        #expect(layout(700, width: width).isTextOnly == (width < 464))
    }

    @Test("The layout only changes when a row comes or goes, however often the pane does")
    func changesSeldom() {
        let changes = stride(from: 700, through: 0, by: -1).map { layout($0) }
            .reduce(into: [UsageHomeLayout]()) { if $0.last != $1 { $0.append($1) } }
        #expect(changes.count == 5)
    }

    @Test("The window is never asked for room, whatever there is to show")
    func asksForNoRoom() async throws {
        let digest = try #require(DebugSamples.usageDigest())
        let host   = NSHostingView(rootView: UsageHomeView(
            greeting: UsageGreeting(isReturning: true, hasProject: true),
            tally   : UsageTally(digest),
            digest  : digest
        ))
        host.frame = CGRect(x: 0, y: 0, width: 760, height: 520)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        #expect(host.fittingSize.width < 50 && host.fittingSize.height < 50)
    }

    @Test("The heights it reckons with are those of the rows")
    func heights() throws {
        let digest = try #require(DebugSamples.usageDigest())
        func height(_ view: some View) -> CGFloat { NSHostingView(rootView: view.fixedSize()).fittingSize.height }

        let greeting = VStack(spacing: 4) {
            Text("Welcome back").font(.system(size: 26, weight: .semibold))
            Text("What should we build?").font(.system(size: 13))
        }
        let measured: [(Row, CGFloat)] = [
            (.greeting, height(greeting)),
            (.numbers, height(UsageSummary(digest: digest, axis: .horizontal))),
            (.heatmap, height(UsageHeatmap(days: digest.days))),
            (.details, max(
                height(UsageTrend(agents: digest.agents).frame(width: UsageHeatmap.width)),
                height(UsageModels(models: digest.models).frame(width: UsageHomeLayout.sideWidth))
            )),
        ]
        for (row, height) in measured {
            #expect(abs(UsageHomeLayout.height(of: row) - height) <= 1, "\(row): \(height)")
        }
    }
}
#endif
