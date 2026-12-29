#if os(macOS)
import SwiftUI

/// A message and its answer with some code, in the measures of the transcript and the code font a chat has around it.
struct SettingsChatSample: View {

    let code: String

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a greeting")
                .padding(.horizontal, RowGeometry.bubblePadding.width)
                .padding(.vertical, RowGeometry.bubblePadding.height)
                .background(Color(theme.bubbleColorName), in: CoCoRadii.shape(BubblePath.cornerRadius))
                .frame(maxWidth: .infinity, alignment: .trailing)

            Text("Here it is, with a fallback for nobody:")

            CodeBoxView(code: code, language: "swift", title: EditorSample.name, onCopy: {})
                .overlay {
                    CoCoRadii.shape(CoCoRadii.codeBox)
                        .strokeBorder(Color.primary.opacity(SettingsInk.hairline))
                }
        }
        .font(.system(size: TranscriptStyle.actualSize.bodyPointSize))
        .foregroundStyle(.primary)
        .allowsHitTesting(false)
    }
}
#endif
