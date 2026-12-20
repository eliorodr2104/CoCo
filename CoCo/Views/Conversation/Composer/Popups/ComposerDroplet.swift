#if os(macOS)
import SwiftUI

/// ComposerDroplet renders a composer popup on Liquid Glass and, until it opens, shrinks it into
/// a drop that pulls out of the composer using the enclosing `GlassEffectContainer`'s native
/// blending.
///
/// `rise` runs from 0, a drop hidden inside the composer glass, to 1, a circle floating
/// `detachLift` above the popup's bottom edge. As the drop crosses the container's native blend
/// distance it stretches slightly and recoils as it separates, with no auxiliary neck shape.
/// `isOpen` then spreads the circle into the popup box. The content keeps its final layout the
/// whole time and only its glass outline, a `ComposerDropletShape`, changes, so the content never
/// slides as it fades in or out.
struct ComposerDroplet: ViewModifier, Animatable {

    /// Diameter of the round drop.
    static var dropSide: CGFloat { 44 }

    /// Height above the popup's bottom edge where the drop floats once detached.
    static var detachLift: CGFloat { 28 }

    /// Distance over which the drop gently stretches while leaving the native glass blend zone.
    private static var stretchDistance: CGFloat {
        max(ComposerGlassContainer<EmptyView>.glassSpacing * 1.2, 1)
    }

    /// Distance over which the stretched drop recoils back into a circle.
    private static var recoilDistance: CGFloat { 12 }

    /// Fraction the drop lengthens while pulling free of the composer glass.
    private static var stretch: CGFloat { 0.14 }

    /// Fraction the drop flattens briefly as it releases.
    private static var recoil: CGFloat { 0.08 }

    var rise: CGFloat

    let isOpen      : Bool
    let cornerRadius: CGFloat
    /// Distance from the popup's bottom edge down to the top of the composer glass.
    let gap         : CGFloat
    let sinkDepth   : CGFloat
    var dropSide    : CGFloat = ComposerDroplet.dropSide
    var detachLift  : CGFloat = ComposerDroplet.detachLift
    var tint        : Color? = nil

    nonisolated var animatableData: CGFloat {
        get { rise }
        set { rise = newValue }
    }

    func body(content: Content) -> some View {
        // Drop bottom below the popup's bottom edge, and its distance above the composer.
        let lift       = sinkDepth * (1 - rise) - detachLift * rise
        let separation = gap - lift
        let elongation = elongation(at: separation)
        let absorption = absorption(at: separation)
        let widthScale = 1 - elongation * 0.5
        let heightScale = 1 + elongation
        // Flatten and shrink straight into the composer's top rim as it merges so no drop body
        // travels visibly behind the translucent composer glass.
        let mergeWidth  = 1 - absorption * absorption
        let mergeHeight = 1 - absorption
        let dropWidth   = max(0, dropSide * widthScale * mergeWidth)
        let dropHeight  = max(0, dropSide * heightScale * mergeHeight)
        let shape       = ComposerDropletShape(
            openness    : isOpen ? 1 : 0,
            dropWidth   : dropWidth,
            dropHeight  : dropHeight,
            dropLift    : lift,
            cornerRadius: cornerRadius
        )

        content
            .clipShape(shape)
            .liquidGlassSurface(
                in  : shape,
                tint: tint
            )
            // Every frame already places the drop from the animated `rise`. The default matched
            // geometry transition would instead grow a reopened popup's glass out of the bottom
            // edge of the nearby composer glass.
            .glassEffectTransition(.identity)
    }

    /// 0 while clear of the rim, ramping smoothly to 1 as the drop finishes merging into the
    /// composer's top edge.
    private func absorption(at separation: CGFloat) -> CGFloat {
        let start: CGFloat = 6
        let end  : CGFloat = -1
        guard separation < start else { return 0 }

        return min(max((start - separation) / (start - end), 0), 1)
    }

    /// Subtle stretch while crossing the native blend zone, followed by a brief recoil into a circle.
    private func elongation(at separation: CGFloat) -> CGFloat {
        guard separation > 0 else { return 0 }
        let pullDistance = Self.stretchDistance
        guard separation >= pullDistance else {
            let pull = separation / pullDistance
            return Self.stretch * pull * pull
        }

        let release = min((separation - pullDistance) / Self.recoilDistance, 1)
        return Self.stretch * (1 - release) * (1 - release) - Self.recoil * sin(.pi * release)
    }
}
#endif
