#if os(macOS)
import SwiftUI

/// The middle of the window with `Details` beside it, on either side of an AppKit divider. SwiftUI's own inspector laid the
/// whole window out twice at each step of a drag, and the middle as wide as if nothing was beside it.
struct DetailsSplit<Main: View, Details: View>: NSViewControllerRepresentable {

    /// Written as AppKit puts them away by itself, and never read here: `link` opens and closes them.
    let isPresented: Binding<Bool>
    let link       : InspectorLink

    @ViewBuilder
    let main: Main

    @ViewBuilder
    let details: Details

    func makeNSViewController(context: Context) -> DetailsSplitController {
        let controller = DetailsSplitController()
        controller.loadViewIfNeeded()
        controller.show(link.isOpen, isAnimated: false)
        controller.onCollapse = { [isPresented] in isPresented.wrappedValue = !$0 }
        controller.onRest     = { [link] in link.restingWidth = $0 }
        link.split            = controller
        return controller
    }

    func updateNSViewController(_ controller: DetailsSplitController, context: Context) {
        controller.main.rootView    = AnyView(main.modifier(Surroundings(outer: context.environment)))
        controller.details.rootView = AnyView(details.modifier(Surroundings(outer: context.environment)))
    }

    /// The room there is. Asked for its own size it would lay out both sides as narrow as they go for the answer.
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: DetailsSplitController, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 640, height: 480))
    }
}

/// What the window has said for all in it, handed on over the AppKit view in between. Not the whole environment: with that
/// come the places the window keeps its focus in, and nothing that is only `focusable` gets the keyboard.
private struct Surroundings: ViewModifier {

    let outer: EnvironmentValues

    func body(content: Content) -> some View {
        content
            #if DEBUG
            .environment(outer[DebugPreviewState.self])
            #endif
            .environment(\.stopShortcut, outer.stopShortcut)
            .environment(\.editorShortcuts, outer.editorShortcuts)
            .environment(\.departureMarks, outer.departureMarks)
            .environment(\.cocoTheme, outer.cocoTheme)
            .environment(\.editorTypography, outer.editorTypography)
            .environment(\.editorPreferences, outer.editorPreferences)
            .environment(\.editorGrammars, outer.editorGrammars)
            .tint(Color(outer.cocoTheme.accentColorName))
    }
}
#endif
