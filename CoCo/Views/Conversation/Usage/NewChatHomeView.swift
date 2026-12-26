#if os(macOS)
import SwiftUI

/// What an empty chat shows over the composer: a greeting, and under it the usage history as far as there is one. It
/// decides once, when the chat opens, so nothing swaps under the reader's eyes.
struct NewChatHomeView: View {

    let services   : AppServices
    let projectName: String?

    @Environment(\.departureMarks)
    private var departureMarks

    /// `nil` for the moment it takes to read what is on disk.
    @State
    private var home: NewChatHome?

    var body: some View {
        // It takes the room it is given and asks for none. The window asks for the smallest size of all that is in it at
        // every key and every step of a panel, and each arrangement of the charts would be measured for the answer.
        Color.clear
            .allowsHitTesting(false)
            .overlay {
                if let home {
                    let greeting = UsageGreeting(isReturning: home.isReturning, hasProject: projectName != nil)
                    if let tally = home.tally {
                        UsageHomeView(greeting: greeting, tally: tally, digest: home.digest)
                    } else {
                        UsageWelcomeView(greeting: greeting)
                            .allowsHitTesting(false)
                    }
                }
            }
            // After onboarding it has to be in the picture taken of the window, which does not wait for the history.
            .onAppear {
                if departureMarks?.isCovering == true, services.isRestored, home == nil {
                    home = NewChatHome(digest: sample ?? services.usageDigest)
                }
            }
            .task(id: services.isRestored) {
                guard services.isRestored, home == nil else { return }

                home = await readHome()
            }
            // Someone turning it on or off in Settings expects to see it.
            .onChange(of: services.showsUsageOnNewChat) {
                guard services.isRestored else { return }

                Task {
                    await services.refreshUsageDigest()
                    home = await readHome()
                }
            }
            #if DEBUG
            .onChange(of: services.debugPreview.showsSampleUsageDashboard) {
                Task { home = await readHome() }
            }
            #endif
    }

    /// Made-up history from the Debug menu.
    private var sample: UsageDigest? {
        #if DEBUG
        services.debugPreview.showsSampleUsageDashboard ? DebugSamples.usageDigest() : nil
        #else
        nil
        #endif
    }

    private func readHome() async -> NewChatHome {
        if let sample {
            return NewChatHome(digest: sample)
        }
        return await NewChatHome(
            own         : services.usageLedger.days(),
            imported    : services.importedUsage.days(),
            digest      : services.usageDigest,
            showsFigures: services.showsUsageOnNewChat
        )
    }
}
#endif
