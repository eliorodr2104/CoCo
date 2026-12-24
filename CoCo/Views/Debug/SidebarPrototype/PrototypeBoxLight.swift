#if DEBUG && os(macOS)
import SwiftUI

/// The boxes of a row, under their words.
struct PrototypeBoxLight: NSViewRepresentable {

    struct Box {

        let id           : PrototypeFilterValue
        let frame        : CGRect
        let color        : Color
        let isChosen     : Bool
        let isHighlighted: Bool
    }

    let boxes  : [Box]
    let isStill: Bool

    func makeNSView(context: Context) -> PrototypeBoxLightView {
        PrototypeBoxLightView()
    }

    func updateNSView(_ view: PrototypeBoxLightView, context: Context) {
        view.show(
            boxes.map { box in
                PrototypeBoxLightView.Box(
                    id           : box.id,
                    frame        : box.frame,
                    color        : box.color.resolve(in: context.environment).cgColor,
                    isChosen     : box.isChosen,
                    isHighlighted: box.isHighlighted
                )
            },
            look: PrototypeBoxLightView.Look(
                ink    : Color.primary.resolve(in: context.environment).cgColor,
                isDark : context.environment.colorScheme == .dark,
                isStill: isStill
            )
        )
    }
}
#endif
