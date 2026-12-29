#if os(macOS)
import SwiftUI

/// The greeting of an empty chat with no figures to show, large and alone.
struct UsageWelcomeView: View {

    /// Where the words are centred, as a share of the space above the composer: just over the middle.
    private static let height: CGFloat = 0.46

    let greeting: UsageGreeting

    @Environment(\.departureMarks)
    private var departureMarks

    var body: some View {
        GeometryReader { proxy in
            words
                .departureMark(departureMarks?.welcome)
                .padding(.horizontal, 32)
                .position(
                    x: proxy.size.width / 2,
                    y: (proxy.size.height * Self.height).rounded()
                )
        }
    }

    private var words: some View {
        VStack(spacing: 10) {
            Text(greeting.title)
                .font(.system(size: 38, weight: .bold))
                .tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
                .modifier(EmptyChatEntrance(order: 0))

            Text(greeting.detail)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .modifier(EmptyChatEntrance(order: 1))
        }
        .multilineTextAlignment(.center)
    }
}
#endif
