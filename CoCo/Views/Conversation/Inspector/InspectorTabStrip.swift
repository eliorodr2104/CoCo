#if os(macOS)
import SwiftUI

/// The tabs of `Details` in a row that scrolls once they are too many, with what adds a terminal staying at its end.
struct InspectorTabStrip: View {

    static let height: CGFloat = 26

    /// Before the first tab and after the last, and over which those that go on out of sight fade.
    private static let edge: CGFloat = 10

    let terminals: [any TerminalSessionProtocol]
    let chosen   : InspectorTab
    let onChoose : (InspectorTab) -> Void
    /// Nil offers none.
    let onNew    : (() -> Void)?
    /// Nil when they can not be closed from here.
    let onClose  : ((any TerminalSessionProtocol) -> Void)?

    @Namespace
    private var marks

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 4) {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: terminals.isEmpty ? 22 : 18) {
                        ForEach(InspectorTab.all(terminals: terminals.map(\.id)), id: \.self) { tab in
                            content(of: tab)
                                .frame(height: Self.height)
                                .overlay(alignment: .bottom) {
                                    if tab == chosen {
                                        InspectorTabLight().matchedGeometryEffect(id: "mark", in: marks)
                                    }
                                }
                                // The place of an × is most of the way to the next tab already.
                                .padding(.trailing, tab.isTerminal && onClose != nil ? -8 : 0)
                        }
                    }
                    // As far in as what adds a terminal takes on the other side: by themselves the project's parts stay in
                    // the middle of the column, over what grows from them.
                    .padding(.leading, terminals.isEmpty && onNew != nil ? 28 : 0)
                    .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: chosen)
                }
                .contentMargins(.horizontal, Self.edge, for: .scrollContent)
                // In the middle for as long as they all fit.
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                    }
                }
                // A terminal that is docked and chosen at once is chosen once it is there, so its tab can be gone to.
                .onChange(of: chosen, initial: true) { old, new in
                    withAnimation(old == new || reducesMotion ? nil : .smooth(duration: 0.28)) {
                        scroll.scrollTo(new, anchor: .center)
                    }
                }
            }
            if let onNew {
                GlyphButton(symbol: "plus", label: "New terminal", help: "New terminal", action: onNew)
            }
        }
        .font(.system(size: 12.5))
        .lineLimit(1)
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    @ViewBuilder
    private func content(of tab: InspectorTab) -> some View {
        switch tab {
        case .section(let section):
            word(section, isChosen: tab == chosen)
        case .terminal(let id):
            if let session = terminals.first(where: { $0.id == id }) {
                InspectorTerminalTab(
                    session : session,
                    isChosen: tab == chosen,
                    onChoose: { onChoose(tab) },
                    onClose : onClose.map { close in { close(session) } }
                )
            }
        }
    }

    private func word(_ section: GitSection, isChosen: Bool) -> some View {
        Button { onChoose(.section(section)) } label: {
            Text(section.title)
                .fontWeight(.medium)
                .foregroundStyle(isChosen ? .primary : .secondary)
                .fixedSize()
                .frame(height: Self.height)
                .contentShape(Rectangle())
                .anchorPreference(key: SectionPlaces.self, value: .bounds) { [AnyHashable(section): $0] }
        }
        .buttonStyle(.plain)
        .help(section.help)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
#endif
