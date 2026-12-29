#if os(macOS)
import SwiftUI

/// A message and its answer with some code, in the colors and the code font a chat has around it.
struct SettingsChatSample: View {

    let code: String

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a greeting view")
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(theme.bubbleColorName), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)

            Text("Here it is:")

            CodeBoxView(code: code, language: "swift", title: EditorSample.name, onCopy: {})
                .overlay {
                    CoCoRadii.shape(CoCoRadii.codeBox)
                        .strokeBorder(Color.primary.opacity(SettingsInk.hairline))
                }
        }
        .font(.callout)
        .foregroundStyle(.primary)
        .allowsHitTesting(false)
    }
}
#endif
