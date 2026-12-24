#if os(macOS)
import SwiftUI

/// The boxes of a row, under their words.
struct SidebarBoxLight: NSViewRepresentable {

    struct Box {

        let id           : SidebarFilterValue
        let frame        : CGRect
        let color        : Color
        let isChosen     : Bool
        let isHighlighted: Bool
    }

    let boxes  : [Box]
    let isStill: Bool

    func makeNSView(context: Context) -> SidebarBoxLightView {
        SidebarBoxLightView()
    }

    func updateNSView(_ view: SidebarBoxLightView, context: Context) {
        view.show(
            boxes.map { box in
                SidebarBoxLightView.Box(
                    id           : box.id,
                    frame        : box.frame,
                    color        : box.color.resolve(in: context.environment).cgColor,
                    isChosen     : box.isChosen,
                    isHighlighted: box.isHighlighted
                )
            },
            look: SidebarBoxLightView.Look(
                ink    : Color.primary.resolve(in: context.environment).cgColor,
                isDark : context.environment.colorScheme == .dark,
                isStill: isStill
            )
        )
    }
}
#endif
