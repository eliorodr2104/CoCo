#if os(macOS)
import SwiftUI

/// What an empty chat says.
struct EmptyChatWelcomeView: View {

    /// Where the words are centred, as a share of the space above the composer: just over the middle.
    private static let height: CGFloat = 0.46

    let projectName: String?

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
            Text(projectName == nil ? "Welcome to CoCo" : "What should we build?")
                .font(.system(size: 38, weight: .bold))
                .tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
                .modifier(EmptyChatEntrance(order: 0))

            Text(projectName == nil
                 ? "Choose a project folder below to start."
                 : "Describe a task, or ask anything about this project.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .modifier(EmptyChatEntrance(order: 1))
        }
        .multilineTextAlignment(.center)
    }
}

#Preview("Empty Chat Welcome · No Project · Dark") {
    EmptyChatWelcomeView(projectName: nil)
        .frame(width: 680, height: 420)
        .background(Color(CoCoTheme.graphite.groundColorName))
        .preferredColorScheme(.dark)
}

#Preview("Empty Chat Welcome · Project · Light") {
    EmptyChatWelcomeView(projectName: "CoCo")
        .frame(width: 680, height: 420)
        .background(Color(CoCoTheme.solarized.groundColorName))
        .environment(\.cocoTheme, .solarized)
        .preferredColorScheme(.light)
}
#endif
