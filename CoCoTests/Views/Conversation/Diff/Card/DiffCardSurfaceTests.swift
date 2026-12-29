#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("The diff's glass over the composer", .serialized, .timeLimit(.minutes(1)))
struct DiffCardSurfaceTests {

    // MARK: Its place

    @Test("It is as high as there is room for up to a limit, and stands on the composer")
    func place() {
        let roomy = DiffCardSurface.place(in: CGRect(x: 40, y: 60, width: 700, height: 900))
        #expect(roomy == CGRect(x: 40, y: 320, width: 700, height: 640))
        let small = CGRect(x: 40, y: 60, width: 700, height: 180)
        #expect(DiffCardSurface.place(in: small) == small)
        #expect(DiffCardSurface.place(in: CGRect(x: 40, y: 60, width: 700, height: 0)).height == 0)
    }

    @Test("It keeps still from one comparison to another, however many lines each has", arguments: [900, 700, 380])
    func keepsItsPlace(height: CGFloat) async throws {
        let bench = try await DiffCardBench(height: height)
        defer { bench.window.close() }
        bench.open()
        try await bench.watch(for: 0.3) {}
        let place = try #require(bench.content)
        #expect(place.height == min(640, height - 80 - 2 * QuoteCardPlacement.gap))
        #expect(place.minY >= QuoteCardPlacement.gap && place.maxY == height - 80 - QuoteCardPlacement.gap)

        #expect(bench.changes.comparisons.count == 3)
        for comparison in bench.changes.comparisons.reversed() + bench.changes.comparisons {
            bench.changes.selectComparison(comparison)
            try await bench.watch(for: 0.2) { #expect(bench.content == place) }
        }
    }

    // MARK: Its light

    @Test("It is at rest when its light begins: by then no edge is off by a pixel, nor will be")
    func rests() {
        for distance in [60.0, 640, 1400] {
            let rest = DiffCardSurface.flight.rest(over: distance) / .seconds(1)
            #expect(rest > DiffCardSurface.flight.response && rest < 0.9)
            for time in stride(from: rest, to: 3, by: 0.005) {
                #expect(abs(DiffCardSurface.flight.value(fromValue: 0, toValue: distance, initialVelocity: 0, time: time) - distance) <= 0.5)
            }
        }
    }

    @Test("The light waits for the glass to come to rest, and goes out by itself", .enabled { await !MotionPreferences.reducesMotion })
    func lightWaits() async throws {
        let bench = try await DiffCardBench()
        defer { bench.window.close() }
        let start = ContinuousClock.now
        bench.open()
        try await bench.wait { bench.card.isLit }
        let place = try #require(bench.content)
        #expect(ContinuousClock.now - start >= DiffCardSurface.flight.rest(over: max(place.width, place.height)))
        try await bench.wait { !bench.card.isLit }
        #expect(bench.card.isOpen)
    }

    @Test("There is no light under Reduce Motion, for a card from nowhere, or for one that is closed on its way", .enabled { await !MotionPreferences.reducesMotion })
    func staysDark() async throws {
        for (reducesMotion, fromWords, closes) in [(true, true, false), (false, false, false), (false, true, true)] {
            let bench = try await DiffCardBench(reducesMotion: reducesMotion)
            defer { bench.window.close() }
            bench.open(fromWords: fromWords)
            if closes {
                try await bench.watch(for: 0.15) {}
                bench.card.cancel()
            }
            try await bench.watch(for: 1.2) { #expect(!bench.card.isLit) }
            #expect(bench.card.isOpen != closes)
        }
    }

    @Test("Only the glass that is open and at rest is lit")
    func lightsOneCard() throws {
        let model = DiffCardModel()
        model.open { nil }
        let first = try #require(model.card).id
        #expect(!model.isLit)
        model.light(first)
        #expect(model.isLit)
        model.cancel()
        #expect(!model.isLit)
        // On its way back it is told late.
        model.light(first)
        #expect(!model.isLit)

        model.open { nil }
        model.light(first)
        #expect(!model.isLit)
        let second = try #require(model.card).id
        model.light(second)
        model.putOut(first)
        #expect(model.isLit)
        model.close(second)
        #expect(!model.isLit)
    }

    @Test(
        "The light runs along the very edge of the glass, all four corners, and from the top right one",
        arguments: [CGSize(width: 740, height: 640), CGSize(width: 620, height: 260), CGSize(width: 480, height: 50), CGSize(width: 90, height: 24)]
    )
    func edge(size: CGSize) {
        let rect    = CGRect(x: 12, y: 30, width: size.width, height: size.height)
        let outline = QuoteOutline(rect, radius: QuoteCardContent.radius)
        let glass   = QuoteCardShape(outline: outline).path(in: .zero)
        // As the glass is drawn: a rounded rectangle of the system's.
        #expect(glass == Path(roundedRect: rect, cornerRadius: QuoteCardContent.radius, style: .continuous))
        #expect(DiffCardEdge(outline: outline, run: 1).path(in: .zero) == glass)
        #expect(DiffCardEdge(outline: outline, run: 0).path(in: .zero).isEmpty)

        // On it, wherever the light has got to: a path of its own was off by a point. Core Graphics' word for it, since
        // SwiftUI's `contains` is wrong about a few points of a curve.
        let line = glass.cgPath.copy(strokingWithWidth: 0.5, lineCap: .butt, lineJoin: .round, miterLimit: 10)
        var off: [CGPoint] = []
        for run in stride(from: 0.05, to: 1, by: 0.05) {
            var parts = 0
            DiffCardEdge(outline: outline, run: run).path(in: .zero).forEach { element in
                if case .move = element { parts += 1 }
                switch element {
                case .move(let point), .line(let point), .curve(let point, _, _), .quadCurve(let point, _):
                    if !line.contains(point) { off.append(point) }
                case .closeSubpath: break
                }
            }
            // One line, with no ends that meet on the way.
            #expect(parts == 1)
        }
        #expect(off.isEmpty)
        // Both ways from there: along the top and down the right side.
        let first = DiffCardEdge(outline: outline, run: 0.1).path(in: .zero).boundingRect
        #expect(abs(first.maxX - rect.maxX) < 0.1 && abs(first.minY - rect.minY) < 0.1)
        #expect(first.minX > rect.midX && first.maxY < rect.maxY)
    }
}
#endif
