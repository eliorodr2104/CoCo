#if os(macOS)
import SwiftUI

/// The theme as a circle of its accent, which grows into a disc with every theme around it.
///
/// It takes the room of the closed circle and the open disc in turn, from the same top trailing corner.
struct ThemePalette: View {

    static let closedSize: CGFloat = 24
    static let openSize  : CGFloat = 158

    private static let swatchSize: CGFloat = 28
    private static let ringRadius: CGFloat = 54

    let selection: CoCoTheme
    /// With where it was chosen, in the window.
    let onSelect: (CoCoTheme, CGRect) -> Void

    @State
    private var isOpen = false

    @State
    private var hovered: CoCoTheme?

    @State
    private var frame: CGRect = .zero

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let size = isOpen ? Self.openSize : Self.closedSize

        ZStack {
            Circle()
                .fill(Color(selection.surfaceColorName))
                .shadow(color: .black.opacity(isOpen ? 0.3 : 0), radius: 14, y: 5)
                .overlay { Circle().strokeBorder(Color.primary.opacity(isOpen ? 0.14 : 0)) }
            ForEach(Array(CoCoTheme.allCases.enumerated()), id: \.element) { index, theme in
                swatch(theme)
                    .scaleEffect(isOpen ? 1 : 0.3)
                    .opacity(isOpen ? 1 : 0)
                    .offset(isOpen ? Self.offset(at: index, of: CoCoTheme.allCases.count) : .zero)
                    .animation(motion?.delay(isOpen ? Double(index) * 0.025 : 0), value: isOpen)
            }
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
            hub
        }
        .frame(width: size, height: size)
        .animation(motion, value: isOpen)
        .background { if isOpen { surroundings } }
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
        // Once the new theme is there, and not before: the old one's picture is taken with the palette open.
        .onChange(of: selection) { isOpen = false }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SettingsItem.theme.title)
    }

    /// The circle that opens it, and in the open one the name of the theme under the pointer.
    private var hub: some View {
        Button {
            isOpen.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(Color(selection.accentColorName))
                    .strokeBorder(Color.primary, lineWidth: 2)
                    .opacity(isOpen ? 0 : 1)
                Text((hovered ?? selection).title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .frame(width: 62)
                    .opacity(isOpen ? 1 : 0)
                    .fixedSize()
            }
            .frame(width: isOpen ? 72 : Self.closedSize, height: isOpen ? 72 : Self.closedSize)
            .contentShape(Circle())
        }
        .buttonStyle(SteadyButtonStyle())
        .contentShape(.focusEffect, Circle())
        .help(isOpen ? "" : "Theme: \(selection.title)")
        .accessibilityLabel(isOpen ? "Close themes" : "Choose a theme")
        .accessibilityValue(selection.title)
    }

    private func swatch(_ theme: CoCoTheme) -> some View {
        let isSelected = theme == selection

        return Button {
            if isSelected { isOpen = false } else { onSelect(theme, frame) }
        } label: {
            Circle()
                // Its ground too: two of the accents are nearly the same blue.
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(theme.accentColorName), location: 0.58),
                            .init(color: Color(theme.groundColorName), location: 0.58),
                        ],
                        startPoint: .topLeading,
                        endPoint  : .bottomTrailing
                    )
                )
                .strokeBorder(Color.primary.opacity(isSelected ? 1 : 0.3), lineWidth: isSelected ? 2 : 1)
                .frame(width: Self.swatchSize, height: Self.swatchSize)
                .scaleEffect(hovered == theme ? 1.14 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(SteadyButtonStyle())
        .contentShape(.focusEffect, Circle())
        .onHover { isOver in
            if isOver {
                hovered = theme
            } else if hovered == theme {
                hovered = nil
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .help(theme.subtitle)
        .accessibilityLabel(theme.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Closes it with Escape, or with a click anywhere around it.
    private var surroundings: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { isOpen = false }
            .padding(-2_000)
            .background {
                Button("Close Themes") { isOpen = false }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
            }
            .accessibilityHidden(true)
    }

    private var motion: Animation? {
        reducesMotion ? nil : .spring(duration: 0.38, bounce: 0.18)
    }

    /// From the middle of the disc, clockwise from the top.
    static func offset(at index: Int, of count: Int) -> CGSize {
        let angle = Double(index) / Double(count) * 2 * .pi - .pi / 2
        return CGSize(width: cos(angle) * ringRadius, height: sin(angle) * ringRadius)
    }
}
#endif
