#if DEBUG && os(macOS)
import SwiftUI

/// The chat's side of the window: something for the glass to be over, and what makes the sidebar move.
struct PrototypeStage: View {

    let prototype: SidebarPrototype

    @Bindable
    var model: PrototypeSidebarModel

    private static let lines = [
        ("You", "The retry keeps the old token when two requests fail together. Can you find out why?"),
        ("CoCo", "Both requests read the token before either refresh is stored, so the second one writes the stale value back. I made the refresh a single task that later callers wait for."),
        ("CoCo", "The store now has one writer. I added a test that fails twenty requests at once and checks that only one refresh leaves the app."),
        ("You", "Good. Does it still work when the network drops in the middle?"),
        ("CoCo", "Yes: the task ends with the error, every caller gets it, and the next request starts a new refresh. The old token is left as it was, so nobody is signed out by a lost connection."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(Array(Self.lines.enumerated()), id: \.offset) { _, line in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(line.0)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Text(line.1)
                                .font(.system(size: 14))
                                .lineSpacing(4)
                        }
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(32)
                .frame(maxWidth: .infinity)
            }

            controls
        }
        .background(Color(model.theme.groundColorName).ignoresSafeArea())
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button("Start a Turn") { model.start() }
                Button("Answer Arrives") { model.reply() }
                Button("Ask Permission") { model.ask() }
                Button("Fail") { model.fail() }
                Button("Sixteen at Once") { model.storm() }
            }
            HStack(spacing: 16) {
                Picker("Theme", selection: $model.theme) {
                    ForEach(CoCoTheme.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Toggle("Dark", isOn: $model.isDark)
                Toggle("Without Motion", isOn: $model.staysStill)
                Spacer()
                Text("\(model.projects.count) projects · \(model.chatCount) chats")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(model.theme.surfaceColorName), in: CoCoRadii.shape(CoCoRadii.card))
        .padding(20)
    }
}
#endif
