#if os(macOS)
import AppKit
import SwiftUI

/// Continuous-corner bubble and quote outlines in flipped coordinates.
nonisolated enum BubblePath {

    static let cornerRadius: CGFloat = 21
    static let tightRadius: CGFloat = 8

    static func path(
        surface: CGRect,
        tightTrailing: Bool
    ) -> CGPath {
        if tightTrailing {
            // User bubbles are tailless continuous capsules/rounded rectangles.
            return RoundedRectangle(
                cornerRadius: cornerRadius,
                style       : .continuous
            )
            .path(in: surface)
            .cgPath
        }
        return UnevenRoundedRectangle(
            topLeadingRadius: cornerRadius,
            bottomLeadingRadius: tightRadius,
            bottomTrailingRadius: cornerRadius,
            topTrailingRadius: cornerRadius,
            style: .continuous
        )
        .path(in: surface)
        .cgPath
    }

    static let quoteRadius = cornerRadius - RowGeometry.quoteInset
    static let quoteBottomRadius: CGFloat = 8

    static func quotePath(block: CGRect) -> CGPath {
        UnevenRoundedRectangle(
            topLeadingRadius: quoteRadius,
            bottomLeadingRadius: quoteBottomRadius,
            bottomTrailingRadius: quoteBottomRadius,
            topTrailingRadius: quoteRadius,
            style: .continuous
        )
        .path(in: block)
        .cgPath
    }

    /// The flash and focus outline around a row that has no bubble of its own.
    static func outline(around surface: CGRect) -> CGPath {
        CoCoRadii.shape(CoCoRadii.control)
            .path(in: surface.insetBy(dx: -8, dy: -4))
            .cgPath
    }

    static func quoteBarPath(block: CGRect) -> CGPath {
        let card = quotePath(block: block)
        return card.subtracting(quotePath(block: block.offsetBy(dx: RowGeometry.quoteBar, dy: 0)))
    }
}
#endif
