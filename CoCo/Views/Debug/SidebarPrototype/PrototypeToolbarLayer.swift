#if DEBUG && os(macOS)
import SwiftUI

/// The toolbar's place in the window: over the split view, since glass in the sidebar and glass in the chat could
/// not melt into each other from their own sides. The sidebar only keeps the room for it.
struct PrototypeToolbarLayer: View {

    @Bindable
    var model: PrototypeSidebarModel

    /// Between the button and the panel, across the edge of the sidebar.
    private static let reach: CGFloat = 26

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    static func opening(isStill: Bool) -> Animation {
        isStill ? .easeOut(duration: 0.14) : .spring(duration: 0.66, bounce: 0.16)
    }

    static func closing(isStill: Bool) -> Animation {
        isStill ? .easeOut(duration: 0.14) : .smooth(duration: 0.46)
    }

    private var isStill: Bool { reducesMotion || model.staysStill }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let slot   = model.toolbarSlot.offsetBy(dx: -origin.x, dy: -origin.y)

            if !model.toolbarSlot.isEmpty {
                if model.showsFilters {
                    // A click on the chat closes them. The sidebar goes on as ever, to be looked at while choosing.
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: close)
                        .padding(.leading, slot.maxX + SidebarMetrics.margin)
                        .accessibilityHidden(true)

                    // For Esc wherever the focus is. The search field has its own.
                    Button("Close the filters", action: close)
                        .keyboardShortcut(.cancelAction)
                        .hidden()
                }

                PrototypeToolbar(
                    progress: model.isFilterOpen ? 1 : 0,
                    morph   : PrototypeFilterMorph(
                        slot       : slot,
                        filterWidth: model.filter.count > 0 ? 46 : slot.height,
                        panel      : CGRect(
                            x     : slot.maxX + Self.reach,
                            y     : slot.minY - 4,
                            width : PrototypeFilterPanel.width,
                            height: PrototypeFilterPanel.height
                        )
                    ),
                    isStill : isStill,
                    onOpen  : open,
                    onClose : close,
                    model   : model
                )
            }
        }
        .ignoresSafeArea()
    }

    private func open() {
        model.showsFilters = true
        withAnimation(Self.opening(isStill: isStill)) {
            model.isFilterOpen = true
        }
    }

    private func close() {
        guard model.isFilterOpen else { return }

        model.highlight(nil)
        withAnimation(Self.closing(isStill: isStill), completionCriteria: .logicallyComplete) {
            model.isFilterOpen = false
        } completion: {
            // Opened again on its way back, it stays.
            if !model.isFilterOpen { model.showsFilters = false }
        }
    }
}
#endif
