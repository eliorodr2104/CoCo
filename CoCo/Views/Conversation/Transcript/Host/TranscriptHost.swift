#if os(macOS)
import AppKit
import SwiftUI

/// TranscriptHost puts the AppKit transcript in the SwiftUI shell (§12.1).
///
/// It only hosts: the controller owns the collection view, its windows and
/// its updates, and outlives any one pass of the SwiftUI body. The text size
/// is the one View > Bigger and Smaller set, remembered for the app
/// (`TextSizeCommands`), and a change relays out without reloading.
/// `topInset` and `bottomInset` are the heights a floating header and
/// composer cover at the top and bottom.
struct TranscriptHost: NSViewRepresentable {

    let controller: TranscriptController

    var topInset   : CGFloat = 0
    /// The height of what floats over the transcript's bottom edge, the composer,
    /// which the last message scrolls clear of.
    var bottomInset: CGFloat = 0

    // Read as the host is made, in its parent's body, which updates when one of them changes.
    let bodyPointSize   : Double
    let fontFamily      : String
    let showsTimes      : Bool
    let opensToolSteps  : Bool
    let editorTypography: EditorTypography
    let theme           : CoCoTheme

    init(
        controller      : TranscriptController,
        topInset        : CGFloat = 0,
        bottomInset     : CGFloat = 0,
        preferences     : ConversationPreferences,
        editorTypography: EditorTypography = .default,
        theme           : CoCoTheme = .graphite
    ) {
        self.controller       = controller
        self.topInset         = topInset
        self.bottomInset      = bottomInset
        self.bodyPointSize    = preferences.bodyPointSize
        self.fontFamily       = preferences.fontFamily
        self.showsTimes       = preferences.showsTimes
        self.opensToolSteps   = preferences.opensToolSteps
        self.editorTypography = editorTypography
        self.theme            = theme
    }

    func makeNSView(context: Context) -> NSView {
        applyStyle()
        controller.hidesScroller = context.environment.departureMarks?.isCovering == true
        let view = controller.view
        // Any width the column gives is fine; the transcript never pushes back horizontally.
        view.setContentHuggingPriority(
            .defaultLow,
            for: .horizontal
        )
        view.setContentCompressionResistancePriority(
            .defaultLow,
            for: .horizontal
        )
        return view
    }

    func updateNSView(
        _ view : NSView,
        context: Context
    ) {
        applyStyle()
        controller.hidesScroller = context.environment.departureMarks?.isCovering == true
    }

    /// Takes what it is offered and asks for no size of its own, so its minimum
    /// is zero whatever width the last layout gave it.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : NSView,
        context   : Context
    ) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    private func applyStyle() {
        let style = TranscriptStyle(
            bodyPointSize      : CGFloat(bodyPointSize),
            fontFamily         : fontFamily,
            showsTimes         : showsTimes,
            opensToolSteps     : opensToolSteps,
            codeFontFamily     : editorTypography.family,
            customCodePointSize: CGFloat(editorTypography.size),
            codeLineSpacing    : editorTypography.lineSpacing,
            usesLigatures      : editorTypography.usesLigatures,
            theme              : theme
        )
        if controller.style != style { controller.style = style }
        if controller.topInset != topInset { controller.topInset = topInset }
        if controller.bottomInset != bottomInset { controller.bottomInset = bottomInset }
    }
}
#endif
