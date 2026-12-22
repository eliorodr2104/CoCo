#if os(macOS)
import AppKit
import SwiftUI

/// CoCo's drawn app mark, used until the asset catalog has an app icon.
struct CoCoAppMark: View {

    var size : CGFloat = 88
    var color: Color = .accentColor

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: size * 0.41, weight: .medium))
                    .foregroundStyle(Color(nsColor: .alternateSelectedControlTextColor))
            }
            .shadow(color: color.opacity(0.28), radius: size * 0.2, y: size * 0.09)
            .accessibilityHidden(true)
    }
}

#Preview("App Mark · Dark") {
    CoCoAppMark()
        .padding(40)
        .preferredColorScheme(.dark)
}
#endif
