#if os(macOS)
import SwiftUI

/// The icon of a kind of file, in its color. From one to the next, a symbol is replaced by a symbol as the
/// `contentTransition` around it says; a logo, which has no such effect, grows in over what was there.
struct LanguageIcon: View {

    let icon  : FileExtensionIcon.Spec
    /// Of the font a symbol is in.
    let size  : CGFloat
    var weight: Font.Weight = .medium

    var body: some View {
        // Over each other, for the one that leaves not to push the one that comes.
        ZStack {
            switch icon.glyph {
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: size, weight: weight))
                    .transition(Self.swap)
            case .logo(let name):
                let side = FileExtensionIcon.Glyph.logoSide(pointSize: size)
                Image(decorative: name)
                    .resizable()
                    .scaledToFit()
                    .frame(width: side, height: side)
                    .id(name)
                    .transition(Self.swap)
            }
        }
        .foregroundStyle(Color(nsColor: FileExtensionIcon.color(named: icon.colorName)))
    }

    private static let swap = AnyTransition.scale(scale: 0.5).combined(with: .opacity)
}
#endif
