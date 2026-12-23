#if os(macOS)
import SwiftUI

/// What an empty chat says.
struct EmptyChatWelcomeView: View {

    let projectName: String?

    @Environment(\.departureMarks)
    private var departureMarks

    var body: some View {
        VStack(spacing: 0) {
            if let projectName {
                Label(projectName, systemImage: "folder")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.bottom, 14)
                    .modifier(EmptyChatEntrance(order: 0))
            }

            Text(projectName == nil ? "Welcome to CoCo" : "What should we build?")
                .font(.system(size: 38, weight: .bold))
                .tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 10)
                .modifier(EmptyChatEntrance(order: 1))

            Text(projectName == nil
                 ? "Choose a project folder below to start."
                 : "Describe a task, or ask anything about this project.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .modifier(EmptyChatEntrance(order: 2))
        }
        .multilineTextAlignment(.center)
        .departureMark(departureMarks?.welcome)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
