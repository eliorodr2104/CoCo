#if os(macOS)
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
}
#endif
