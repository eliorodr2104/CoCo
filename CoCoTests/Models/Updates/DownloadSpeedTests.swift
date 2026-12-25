import Testing
@testable import CoCo

@Suite("The speed of a download")
struct DownloadSpeedTests {

    private let start = ContinuousClock.now

    @Test("There is none before a whole moment, and then what came in over it")
    func first() {
        var speed = DownloadSpeed(at: start)
        let told1 = speed.receive(500, at: start + .milliseconds(100))
        #expect(!told1)
        #expect(speed.rate == nil)
        let told2 = speed.receive(500, at: start + .milliseconds(500))
        #expect(told2)
        #expect(abs((speed.rate ?? 0) - 2000) < 0.01)
    }

    @Test("A change of pace moves it part of the way, and gets there")
    func settles() {
        var speed = DownloadSpeed(at: start)
        _ = speed.receive(1000, at: start + .seconds(1))
        _ = speed.receive(3000, at: start + .seconds(2))
        let next = speed.rate ?? 0
        #expect(next > 1000 && next < 3000)
        for second in 3 ... 12 { _ = speed.receive(3000, at: start + .seconds(second)) }
        #expect(abs((speed.rate ?? 0) - 3000) < 5)
    }

    @Test("Nothing coming in is no speed, and nothing is divided by no time")
    func edges() {
        var speed = DownloadSpeed(at: start)
        let told3 = speed.receive(1000, at: start)
        #expect(!told3)
        _ = speed.receive(-1000, at: start + .seconds(1))
        #expect(speed.rate == 1000)
        var still = DownloadSpeed(at: start)
        let told4 = still.receive(0, at: start + .seconds(1))
        #expect(told4)
        #expect(still.rate == 0)
    }
}
