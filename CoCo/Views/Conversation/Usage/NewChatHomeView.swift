#if os(macOS)
import SwiftUI

/// What an empty chat shows over the composer: the usage history when there is enough of it, a few
/// words otherwise. It decides once, when the chat opens, so nothing swaps under the reader's eyes.
struct NewChatHomeView: View {

    private enum Home {

        case welcome
        case usage(UsageDigest, sampleLimits: ProviderLimits? = nil)
    }

    let services   : AppServices
    let projectName: String?

    /// `nil` for the moment it takes to read what is on disk at launch.
    @State
    private var home: Home?

    init(services: AppServices, projectName: String?) {
        self.services    = services
        self.projectName = projectName
        _home            = State(initialValue: services.isRestored ? Self.home(services) : nil)
    }

    var body: some View {
        // It takes the room it is given and asks for none. The window asks for the smallest size of all that is in it at
        // every key and every step of a panel, and each arrangement of the charts would be measured for the answer.
        Color.clear
            .allowsHitTesting(false)
            .overlay {
                switch home {
                    case .usage(let digest, let sampleLimits):
                        UsageHomeView(
                            services    : services,
                            digest      : digest,
                            projectName : projectName,
                            sampleLimits: sampleLimits
                        )
                    case .welcome:
                        EmptyChatWelcomeView(projectName: projectName)
                            .allowsHitTesting(false)
                    case nil:
                        EmptyView()
                }
            }
            .onChange(of: services.isRestored) {
                home = home ?? Self.home(services)
            }
            // Someone turning it on or off in Settings expects to see it.
            .onChange(of: services.showsUsageOnNewChat) {
                guard services.isRestored else { return }

                Task {
                    await services.refreshUsageDigest()
                    home = Self.home(services)
                }
            }
            #if DEBUG
            .onChange(of: services.debugPreview.showsSampleUsageDashboard) {
                home = Self.home(services)
            }
            #endif
    }

    private static func home(_ services: AppServices) -> Home {
        #if DEBUG
        if services.debugPreview.showsSampleUsageDashboard, let sample = DebugSamples.usageDigest() {
            return .usage(sample, sampleLimits: DebugSamples.codexLimits())
        }
        #endif
        return services.usageDigest.map { .usage($0) } ?? .welcome
    }
}
#endif
