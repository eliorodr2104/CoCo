#if os(macOS)
import SwiftUI

/// The toolbar's place in the window: over the split view, since glass in the sidebar and glass in the chat could
/// not melt into each other from their own sides. The sidebar only keeps the room for it.
struct SidebarToolbarLayer: View {

    @Bindable
    var model: SidebarViewModel

    /// Whether the project's files are under it, and not the chats.
    var showsFiles = false
    /// Those files; nil when the project has no folder.
    var tree      : FileTreeModel?
    /// Opens the first file that was found.
    var onSubmit  : () -> Void = {}
    let onNewChat : () -> Void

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

                SidebarToolbar(
                    progress  : model.isFilterOpen ? 1 : 0,
                    files     : showsFiles ? 1 : 0,
                    morph     : SidebarFilterMorph(
                        slot       : slot,
                        filterWidth: model.filter.count > 0 && !showsFiles ? 46 : slot.height,
                        panel      : CGRect(
                            // Over the sidebar in a window too narrow for both.
                            x     : max(min(slot.maxX + Self.reach, proxy.size.width - SidebarFilterPanel.width - 12), 12),
                            y     : slot.minY - 4,
                            width : SidebarFilterPanel.width,
                            height: SidebarFilterPanel.height(of: model.filterGroups)
                        )
                    ),
                    isStill   : reducesMotion,
                    showsFiles: showsFiles,
                    tree      : tree,
                    onNewChat : {
                        close()
                        onNewChat()
                    },
                    onSubmit  : onSubmit,
                    onOpen    : open,
                    onClose   : close,
                    model     : model
                )
                .animation(reducesMotion ? nil : .smooth(duration: 0.42), value: showsFiles)
                // Its search field is a view of AppKit's, and one of those hides the pointers of all that is behind it:
                // over the whole window it would take the one that resizes the columns. So it has that room only while
                // the panel needs it.
                .frame(
                    width    : model.showsFilters ? nil : slot.maxX,
                    height   : model.showsFilters ? nil : slot.maxY,
                    alignment: .topLeading
                )
            }
        }
        .ignoresSafeArea()
        // They are of the chats.
        .onChange(of: showsFiles, close)
        .onDisappear {
            // Put away with the sidebar, or its window, they are shut the next time.
            model.highlight(nil)
            model.isFilterOpen = false
            model.showsFilters = false
        }
    }

    private func open() {
        // Both in one: set before it, the first can leave the second without its animation, and the panel shut.
        withAnimation(Self.opening(isStill: reducesMotion)) {
            model.showsFilters = true
            model.isFilterOpen = true
        }
    }

    private func close() {
        guard model.isFilterOpen else { return }

        model.highlight(nil)
        withAnimation(Self.closing(isStill: reducesMotion), completionCriteria: .logicallyComplete) {
            model.isFilterOpen = false
        } completion: {
            // Opened again on its way back, it stays.
            if !model.isFilterOpen { model.showsFilters = false }
        }
    }
}
#endif
