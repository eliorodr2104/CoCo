#if os(macOS)
import SwiftUI

/// The picker of `Details`, with the comparisons growing from `Changes`. They go back up into it when the commits or
/// the worktrees are looked at.
struct InspectorHead: View {

    let changes: GitChangesViewModel

    /// From the words to the comparisons, for the lines that join them.
    private static let gap: CGFloat = 16
    /// Under the comparisons, and under the words when there are none.
    private static let foot: CGFloat = 12

    @State
    private var isOpen = true

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var animation: Animation { reducesMotion ? SectionTransition.reduced : SectionTransition.animation }

    var body: some View {
        let isAway = !isOpen && !reducesMotion

        VStack(spacing: 0) {
            SectionWords(
                sections: GitSection.allCases,
                chosen  : changes.section,
                title   : { section, _ in section.title },
                help    : \.help,
                onChoose: changes.select
            )
            .frame(maxWidth: .infinity)

            SectionWords(changes: changes, mark: .ground)
                .frame(maxWidth: .infinity)
                .padding(.top, Self.gap)
                .offset(y: isAway ? -Self.gap : 0)
                .blur(radius: isAway ? 5 : 0)
                .opacity(isOpen ? 1 : 0)
                .animation(animation, value: isOpen)
                .disabled(!isOpen)
                .accessibilityHidden(!isOpen)
                // They stay, for the lines to go back from where they are.
                .frame(height: isOpen ? Self.gap + SectionWords<GitComparison>.groundHeight : 0, alignment: .top)
        }
        .overlayPreferenceValue(SectionPlaces.self) { places in
            GeometryReader { proxy in
                if let root = places[GitSection.changes].map({ proxy[$0] }), let chosen = places[changes.comparison].map({ proxy[$0] }) {
                    SectionBranches(
                        root  : CGPoint(x: root.midX, y: root.maxY),
                        tips  : changes.comparisons.compactMap { places[$0].map { proxy[$0].midX } },
                        chosen: chosen.midX,
                        isOpen: isOpen,
                        height: Self.gap
                    )
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, Self.foot)
        .onAppear { isOpen = changes.section == .changes }
        .onChange(of: changes.section) { _, section in
            // What is under them makes room at once under Reduce Motion, and does not travel.
            withAnimation(reducesMotion ? nil : animation) { isOpen = section == .changes }
        }
    }
}
#endif
