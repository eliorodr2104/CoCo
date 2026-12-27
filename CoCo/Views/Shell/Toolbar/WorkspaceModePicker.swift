#if os(macOS)
import SwiftUI

/// What the window is for, first in its toolbar: the chat, or the project's files with the chat beside them.
struct WorkspaceModePicker: View {

    /// The room it takes from the chat's title.
    static let width: CGFloat = 116

    let model: ShellModel

    /// The agent asked something, and what it asked is not on screen.
    private var isAwaited: Bool {
        !model.isChatShown && model.conversation.composer.isAwaitingPermission
    }

    var body: some View {
        SettingsSegmented(
            title    : "Workspace",
            values   : WorkspaceMode.allCases,
            label    : \.title,
            selection: Binding(get: { model.editor.mode }, set: model.go),
            height   : InspectorToolbarPose.side - 8,
            textSize : 13,
            hasTrack : false
        )
        .overlay(alignment: .topLeading) {
            if isAwaited {
                Circle()
                    .fill(.orange)
                    .frame(width: 7, height: 7)
                    .offset(x: 6, y: 6)
                    .transition(.scale.combined(with: .opacity))
                    .help("The agent waits for your answer")
                    .accessibilityLabel("The agent waits for your answer")
            }
        }
        .animation(.easeOut(duration: 0.16), value: isAwaited)
        .padding(2)
        .liquidGlassSurface(in: Capsule())
        // In line with the tabs of the files under it.
        .padding(.leading, 7)
    }
}
#endif
