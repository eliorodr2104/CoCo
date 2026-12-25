#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("The workspace, built a part at a time behind onboarding")
struct OnboardingDeparturePartTests {

    /// Whether what `stage` holds back is there.
    private func shows(_ stage: OnboardingDepartureMarks.Stage, while marks: OnboardingDepartureMarks?) -> Bool {
        let part = NSView()
        let host = NSHostingView(rootView: OnboardingDeparturePart(stage: stage) { WindowAnchor(view: part) }.environment(\.departureMarks, marks))
        host.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        host.layoutSubtreeIfNeeded()
        return part.isDescendant(of: host)
    }

    @Test("A part waits for its stage, and is there from the start when onboarding does not lead to it")
    func waits() {
        let marks = OnboardingDepartureMarks()
        #expect(shows(.sidebar, while: marks) && shows(.home, while: marks))
        #expect(shows(.sidebar, while: nil) && shows(.home, while: nil))

        marks.stage = .composer
        #expect(!shows(.sidebar, while: marks) && !shows(.home, while: marks))
        marks.stage = .sidebar
        #expect(shows(.sidebar, while: marks) && !shows(.home, while: marks))
        marks.stage = .home
        #expect(shows(.sidebar, while: marks) && shows(.home, while: marks))
    }
}
#endif
