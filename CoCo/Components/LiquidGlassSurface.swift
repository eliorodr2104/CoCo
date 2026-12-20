#if os(macOS)
import SwiftUI

/// LiquidGlassSurface applies native macOS 26 Liquid Glass in `shape`, falling back to a solid
/// surface tone with a subtle border when Reduce Transparency is enabled.
struct LiquidGlassSurface<Surface: InsettableShape>: ViewModifier {

    let shape: Surface
    var tint : Color? = nil
    /// Reacts to the pointer and to presses, for surfaces that are controls themselves.
    var isInteractive = false

    /// Read from the environment, so toggling the system setting updates open windows.
    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.cocoTheme)
    private var theme

    init(
        in shape     : Surface,
        tint         : Color? = nil,
        isInteractive: Bool = false
    ) {
        self.shape         = shape
        self.tint          = tint
        self.isInteractive = isInteractive
    }

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !reducesTransparency {
            let glass: Glass = tint.map { .regular.tint($0) } ?? .regular
            content
                .glassEffect(
                    glass.interactive(isInteractive),
                    in: shape
                )
        } else {
            let baseStyle: AnyShapeStyle = if reducesTransparency {
                AnyShapeStyle(Color(theme.surfaceColorName))
            } else {
                AnyShapeStyle(.regularMaterial)
            }
            content
                // In front of the base: behind it, an opaque base would hide the tint.
                .background {
                    if let tint {
                        shape.fill(tint)
                    }
                }
                .background(
                    baseStyle,
                    in: shape
                )
                .overlay {
                    shape.strokeBorder(Color.primary.opacity(reducesTransparency ? 0.22 : 0.1))
                }
        }
    }
}

extension View {

    /// Renders this view on a native Liquid Glass surface clipped to `shape`.
    func liquidGlassSurface<Surface: InsettableShape>(
        in shape     : Surface,
        tint         : Color? = nil,
        isInteractive: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassSurface(
                in           : shape,
                tint         : tint,
                isInteractive: isInteractive
            )
        )
    }
}
#endif
