#if os(macOS)
import SwiftUI

/// What an agent did to the lines above, and the way back for those alone.
///
/// It keeps to one row, and has the same room whatever it says: that is known before any is made, as a file that was
/// written anew has many.
struct EditorHunkCard: View {

    static let height: CGFloat = 33

    private static let pill   : CGFloat = 25
    private static let padding: CGFloat = 10

    let hunk  : EditorHunk
    let style : EditorStyle
    let width : CGFloat
    /// Where the text begins beside it.
    let inset : CGFloat
    /// Of the bar beside the lines, which goes on here.
    let color : Color
    let onUndo: () -> Void
    let onKeep: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            if let provider = hunk.provider {
                ProviderIcon(provider: provider, size: 12, showsBadge: false)
                    .accessibilityHidden(true)
            }
            Text(Self.words(for: hunk))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .lineLimit(1)
            Button("Undo", action: onUndo)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.mini)
                .tint(.primary)
                .padding(.leading, 3)
                .help("Put back what was here before. The rest of the file stays as it is.")
                .accessibilityLabel("Undo: \(Self.words(for: hunk))")
            Button(action: onKeep) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Keep the change")
            .accessibilityLabel("Keep the change")
        }
        .padding(.leading, Self.padding)
        .padding(.trailing, 5)
        .frame(height: Self.pill)
        .background(Color(style.theme.surfaceColorName), in: .capsule)
        .overlay { Capsule().strokeBorder(.primary.opacity(0.08)) }
        .padding(.leading, inset - Self.padding)
        .padding(.trailing, 16)
        .padding(.top, 3)
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .background(alignment: .leading) {
            color
                .frame(width: LineNumbers.barWidth)
                .padding(.leading, LineNumbers.barPlace)
                .opacity(hunk.range.length > 0 ? 1 : 0)
        }
        // The line of the caret is as high as the room is.
        .background(Color(style.theme.groundColorName))
        .environment(\.colorScheme, style.appearance)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.words(for: hunk))
    }

    /// What was done to the lines above, in a few words.
    static func words(for hunk: EditorHunk) -> String {
        let who  = hunk.provider?.title ?? "Another app"
        let what = hunk.after.isEmpty ? "deleted" : hunk.before.isEmpty ? "added" : "changed"
        return "\(who) \(what) \(hunk.lineCount == 1 ? hunk.after.isEmpty ? "a line" : "this line" : "\(hunk.lineCount) lines")"
    }
}
#endif
