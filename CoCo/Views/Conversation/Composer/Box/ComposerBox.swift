#if os(macOS)
import SwiftUI

/// ComposerBox renders the composer's one body of glass: attachments, the field, a bottom row of
/// controls, and optional strips standing in a shoulder on its top edge.
struct ComposerBox: View {

    nonisolated static let cornerRadius = ComposerBodyShape.cornerRadius
    static let fieldInset   : CGFloat = 16
    static let rowInset     : CGFloat = 8
    static let controlHeight: CGFloat = 32

    /// Hover shape of the row's controls, concentric with the box around them.
    static let controlShape = CoCoRadii.shape(
        CoCoRadii.concentric(outer: cornerRadius, padding: rowInset)
    )

    /// What lights one of the row's buttons: a little under the pointer, plainly while the panel it opens is out. That one
    /// is a colour, because the glass takes most of the light out of a secondary style.
    static func controlLight(isHovered: Bool, isOpen: Bool) -> AnyShapeStyle {
        isOpen
            ? AnyShapeStyle(Color.primary.opacity(0.2))
            : AnyShapeStyle(.secondary.opacity(isHovered ? 0.16 : 0))
    }

    /// The box's quieter words, such as its placeholder. The system's secondary label falls below
    /// 4.5:1 on glass with bright code under it.
    static let quietLabel = "ComposerQuietLabel"

    /// Tint of every composer glass surface: still glass, and enough of the theme for text to stay
    /// readable whatever scrolls under it.
    static func glassTint(_ theme: CoCoTheme) -> Color {
        Color(theme.surfaceColorName).opacity(0.5)
    }

    let controls: Controls
    let strip   : AnyView?
    let attach  : (() -> Void)?
    let field   : ComposerField
    let actions : AnyView

    @State
    private var stripHeight: CGFloat = 0

    @Environment(\.composerBoxParts)
    private var reportPart

    @Environment(\.composerSwell)
    private var swell

    @Environment(\.departureMarks)
    private var departureMarks

    var body: some View {
        VStack(spacing: 0) {
            if let strip {
                strip
                    .part(
                        .strip,
                        reportPart
                    )
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        stripHeight = height
                    }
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
            .departureMark(departureMarks?.composer)
            .part(
                .box,
                reportPart
            )
        }
        // Strips and box are the content of one sheet of glass.
        .modifier(
            ComposerPanelHost(
                panel     : controls.panel,
                shoulder  : stripHeight,
                rise      : controls.rise,
                swell     : swell,
                rim       : controls.rim,
                isTakingIn: controls.isTakingIn,
                steers    : controls.steers,
                landings  : controls.landings,
                onAttach  : controls.onAttach
            )
        )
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
