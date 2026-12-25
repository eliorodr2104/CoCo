#if os(macOS)
import SwiftUI

/// A feature as the app itself has it, with made-up content: the same views, that can be tried on the spot. Nothing done
/// here reaches an agent, the settings or the disk.
struct HighlightPreview: View {

    static let size = CGSize(width: 432, height: 264)

    let feature: ReleaseHighlight.Feature

    var body: some View {
        switch feature {
        case .livePlan:         LivePlanPreview()
        case .questionCard:     QuestionPreview()
        case .permissionPicker: PermissionPreview()
        case .commands:         CommandsPreview()
        case .apiProfiles:      APIProfilesPreview()
        case .frameRate:        FrameRateChart()
        }
    }
}
#endif
