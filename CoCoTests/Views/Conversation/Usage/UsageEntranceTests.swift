#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

@MainActor
@Suite("Usage dashboard entrance")
struct UsageEntranceTests {

    @Test("The rows come in one after the other, and all at once without motion")
    func order() {
        #expect((0 ..< 3).map { UsageEntrance.delay(of: $0, isStill: true) } == [0, 0, 0])

        let delays = (0 ..< 3).map { UsageEntrance.delay(of: $0, isStill: false) }
        #expect(delays.first == 0 && delays == delays.sorted() && Set(delays).count == 3)
        #expect(delays.allSatisfy { $0 < 0.2 })
    }

    @Test("The greeting comes in first and the rest follows from the top", arguments: [1_000, 500] as [CGFloat])
    func greetingLeads(width: CGFloat) {
        let layout = UsageHomeLayout(fitting: CGSize(width: width, height: 900), lowest: .details)
        let shown  = UsageHomeLayout.Row.allCases.filter(layout.shows)
        let delays = shown.map { UsageEntrance.delay(of: layout.order(of: $0), isStill: false) }
        #expect(shown.first == .greeting && delays.first == 0)
        #expect(delays == delays.sorted() && Set(delays).count == shown.count)
        #expect(delays.allSatisfy { $0 < 0.2 })
    }
}
#endif
