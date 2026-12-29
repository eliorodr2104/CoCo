#if os(macOS)
import SwiftUI

/// The comparisons, growing from the tab of the changes in the toolbar over them. They go back up into it when another
/// part of the project is looked at.
struct InspectorHead: View {

    /// Between the toolbar and the comparisons.
    private static let gap: CGFloat = 7
    /// Between the column's edge and the comparisons.
    private static let inset: CGFloat = 8

    let changes: GitChangesViewModel
    /// Whether there is something to compare, and it is looked at.
    let isShown: Bool

    /// Where the tab of the changes ends, from the column's edge and from the top of the window.
    @Binding
    var root: CGPoint?

    @State
    private var isOpen = true

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var animation: Animation { reducesMotion ? SectionTransition.reduced : SectionTransition.animation }

    var body: some View {
        let isAway = !isOpen && !reducesMotion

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
            .overlayPreferenceValue(SectionPlaces.self) { places in
                GeometryReader { proxy in
                    if let root, let chosen = places[changes.comparison].map({ proxy[$0] }) {
                        let frame = proxy.frame(in: .global)
                        let start = CGPoint(x: root.x - Self.inset, y: root.y - frame.minY)
                        SectionBranches(
                            root  : start,
                            tips  : changes.comparisons.compactMap { places[$0].map { proxy[$0].midX } },
                            chosen: chosen.midX,
                            choice: changes.comparison,
                            isOpen: isOpen,
                            height: max(Self.gap - start.y, 0)
                        )
                        // Not from a tab that was scrolled out of sight.
                        .opacity(start.x > 0 && start.x < frame.width ? 1 : 0)
                    }
                }
            }
            .padding(.horizontal, Self.inset)
            .onAppear { isOpen = isShown }
            .onChange(of: isShown) { _, isShown in
                // What is under them makes room at once under Reduce Motion, and does not travel.
                withAnimation(reducesMotion ? nil : animation) { isOpen = isShown }
            }
    }
}
#endif
