#if os(macOS)
import SwiftUI

/// A part of the workspace that is built at its own `OnboardingDepartureMarks.Stage` when onboarding gives way to it,
/// and is there from the start otherwise. The rest of the window does not follow the stages.
struct OnboardingDeparturePart<Content: View>: View {

    let stage: OnboardingDepartureMarks.Stage

    @ViewBuilder
    let content: Content

    @Environment(\.departureMarks)
    private var departureMarks

    var body: some View {
        if let departureMarks, departureMarks.stage.rawValue < stage.rawValue {
            Color.clear
        } else {
            content
        }
    }
}
#endif
