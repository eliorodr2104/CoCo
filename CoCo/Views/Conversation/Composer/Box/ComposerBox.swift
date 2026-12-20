#if os(macOS)
import SwiftUI

/// ComposerBox renders the rounded graphite composer container with attachments above the field,
/// a bottom row of controls, and optional strips tucked behind the box's top edge.
struct ComposerBox: View {

    nonisolated static let cornerRadius: CGFloat = 20
    static let joinedRadius : CGFloat = 6
    static let fieldInset   : CGFloat = 16
    static let rowInset     : CGFloat = 8
    static let controlHeight: CGFloat = 32
    static let stripInset   : CGFloat = 14

    /// Hover shape of the row's controls, concentric with the box around them.
    static let controlShape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: cornerRadius, padding: rowInset)
    )

    /// Tint of every composer glass surface: enough of the theme to belong to it, and still glass.
    static func glassTint(_ theme: CoCoTheme) -> Color {
        Color(theme.surfaceColorName).opacity(0.35)
    }

    let controls: Controls
    let strip   : AnyView?
    let attach  : (() -> Void)?
    let field   : ComposerField
    let actions : AnyView

    @State
    private var stripHeight: CGFloat = 0

    @State
    private var narrowHeight: CGFloat = 0

    @Environment(\.composerBoxParts)
    private var reportPart

    @Environment(\.composerSwell)
    private var swell

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.departureMarks)
    private var departureMarks

    private var hasFullWidthStrip: Bool {
        stripHeight - narrowHeight > 0.5
    }

    var body: some View {
        VStack(spacing: 0) {
            if let strip {
                strip
                    .padding(
                        .horizontal,
                        -Self.stripInset
                    )
                    .part(
                        .strip,
                        reportPart
                    )
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        stripHeight = height
                    }
                    .onPreferenceChange(NarrowStripHeight.self) { height in
                        narrowHeight = height
                    }
                    .zIndex(0)
            }

            VStack(
                alignment: .leading,
                spacing  : 0
            ) {
                if let attachments = controls.attachments {
                    attachments.part(
                        .attachments,
                        reportPart
                    )
                }

                field
                    .part(
                        .field,
                        reportPart
                    )
                    .padding(
                        .horizontal,
                        Self.fieldInset
                    )
                    .padding(
                        .top,
                        14
                    )
                    .padding(
                        .bottom,
                        6
                    )

                controlRow
            }
            .liquidGlassSurface(
                in  : boxShape.inset(by: -swell),
                tint: Self.glassTint(theme)
            )
            .departureMark(departureMarks?.composer)
            .animation(
                ComposerBar.stripAnimation,
                value: hasFullWidthStrip
            )
            .part(
                .box,
                reportPart
            )
            .zIndex(1)
        }
        .frame(maxWidth: ConversationLayout.columnWidth)
        .padding(
            .horizontal,
            16
        )
        .padding(
            .bottom,
            20
        )
    }

    private var boxShape: UnevenRoundedRectangle {
        let topRadius = strip != nil && hasFullWidthStrip
            ? Self.joinedRadius
            : Self.cornerRadius

        return UnevenRoundedRectangle(
            topLeadingRadius    : topRadius,
            bottomLeadingRadius : Self.cornerRadius,
            bottomTrailingRadius: Self.cornerRadius,
            topTrailingRadius   : topRadius,
            style               : .continuous
        )
    }

    private var controlRow: some View {
        HStack(spacing: 4) {
            if let attach {
                AttachButton(action: attach)
                    .part(
                        .attach,
                        reportPart
                    )
            }
            if let mode = controls.mode {
                mode.part(
                    .mode,
                    reportPart
                )
            }
            if let connectors = controls.connectors {
                connectors.part(
                    .connectors,
                    reportPart
                )
            }

            Spacer(minLength: 8)

            if let model = controls.model {
                model.part(
                    .model,
                    reportPart
                )
            }

            actions.part(
                .actions,
                reportPart
            )
        }
        .frame(height: Self.controlHeight)
        .padding(
            .horizontal,
            Self.rowInset
        )
        .padding(
            .bottom,
            Self.rowInset
        )
    }
}
#endif
