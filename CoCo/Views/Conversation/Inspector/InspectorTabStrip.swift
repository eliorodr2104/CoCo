#if os(macOS)
import SwiftUI

/// The open tabs of `Details` in a row that scrolls once they are too many.
struct InspectorTabStrip: View {

    static let height: CGFloat = 26

    /// Before the first tab and after the last, and over which those that go on out of sight fade.
    private static let edge: CGFloat = 14

    /// What is beside the middle of the window, first of all.
    var beside   : InspectorBeside?
    let sections : [GitSection]
    let terminals: [any TerminalSessionProtocol]
    /// Whose terminals they are.
    let scope    : TerminalScope?
    let chosen   : InspectorTab?
    let onChoose : (InspectorTab) -> Void
    /// Nil for a tab that can not be closed from here.
    let onClose  : (InspectorTab) -> (() -> Void)?

    /// Where the tab of the changes ends, for the lines that go down from it: so far from the column's edge, and so far down
    /// the window. Across the window it would be another place at each step of a resize, and all of `Details` made for it.
    @Binding
    var root: CGPoint?

    @Namespace
    private var marks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                // The place of an × is most of the way to the next tab already.
                LazyHStack(spacing: 10) {
                    ForEach(InspectorTab.all(beside: beside?.tab, sections: sections, terminals: terminals.map(\.id)), id: \.self) { tab in
                        item(tab)
                            .frame(height: Self.height)
                            .overlay(alignment: .bottom) {
                                if tab == chosen {
                                    InspectorTabLight().matchedGeometryEffect(id: "mark", in: marks)
                                }
                            }
                            // One without an × is as far from the next as the others.
                            .padding(.trailing, onClose(tab) == nil ? InspectorTabItem.closeWidth : 0)
                    }
                }
                .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: chosen)
            }
            .contentMargins(.horizontal, Self.edge, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                }
            }
            // A tab that is opened and chosen at once is chosen once it is there, so it can be gone to.
            .onChange(of: chosen, initial: true) { old, new in
                guard let new else { return }

                withAnimation(old == new || reducesMotion ? nil : .smooth(duration: 0.28)) {
                    scroll.scrollTo(new, anchor: .center)
                }
            }
        }
        .font(.system(size: 12.5))
        .lineLimit(1)
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Details tabs")
    }

    @ViewBuilder
    private func item(_ tab: InspectorTab) -> some View {
        switch tab {
        case .chat, .file:
            if let beside {
                InspectorTabItem(
                    name         : beside.name,
                    help         : beside.help,
                    fileExtension: beside.fileExtension,
                    isChosen     : tab == chosen,
                    onChoose     : { onChoose(tab) },
                    onClose      : onClose(tab)
                )
            }
        case .section(let section):
            InspectorTabItem(
                name    : section.title,
                help    : section.help,
                isChosen: tab == chosen,
                onChoose: { onChoose(tab) },
                onClose : onClose(tab)
            )
            .onGeometryChange(for: CGPoint?.self) { proxy in
                section == .changes
                    ? CGPoint(x: proxy.frame(in: .named(InspectorToolbarRow.space)).midX, y: proxy.frame(in: .global).maxY)
                    : nil
            } action: { place in
                if let place { root = place }
            }
        case .terminal(let id):
            if let session = terminals.first(where: { $0.id == id }) {
                let name = InspectorTabItem.name(of: session.title)
                InspectorTabItem(
                    name    : name,
                    help    : name,
                    state   : session.state,
                    origin  : scope.flatMap(session.origin),
                    isChosen: tab == chosen,
                    onChoose: { onChoose(tab) },
                    onClose : onClose(tab)
                )
            }
        }
    }
}
#endif
