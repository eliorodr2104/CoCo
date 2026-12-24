import SwiftUI

/// Every line and node of the tree, in one place over the rows, for the part of the list that is drawn. All of it is
/// still: what goes on moving is in `SidebarSapView`.
struct SidebarTree: View {

    let model    : SidebarViewModel
    let window   : ClosedRange<CGFloat>
    /// The chat under the pointer.
    let hoveredID: UUID?
    let isStill  : Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.colorSchemeContrast)
    private var contrast

    /// Opaque, so that a line over another hides it and does not add to it.
    private var rest: Color {
        Color(theme.surfaceColorName).mix(with: .primary, by: contrast == .increased ? 0.5 : 0.2)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(SidebarTrunk.trunks(in: model.rows, window: window)) { trunk in
                line(trunk)
            }

            ForEach(model.rows.filter { window.contains($0.y) }) { row in
                if let thread = row.thread, reach(of: thread) != .none {
                    let reach = self.reach(of: thread)
                    SidebarRoot(reach: reach, rest: rest, color: color(of: reach), isStill: isStill)
                        .opacity(model.isDimmed(thread) ? 0.26 : 1)
                        .animation(.easeOut(duration: 0.16), value: model.isDimmed(thread))
                        .offset(y: row.y)
                        .transition(.opacity.animation(.easeOut(duration: 0.12)))
                }
            }

            if let row = model.rows.first(where: { $0.id == hoveredID }),
               let header = model.rows.first(where: { $0.id == row.groupID }),
               let thread = row.thread {
                let reach = self.reach(of: thread)
                SidebarLitBranch(
                    top    : max(header.trunkTop, window.lowerBound),
                    y      : row.anchorY,
                    reach  : reach,
                    color  : color(of: reach),
                    isStill: isStill
                )
                .id(row.groupID)
                .transition(.opacity.animation(.easeOut(duration: 0.14)))
            }
        }
        .animation(.easeOut(duration: 0.14), value: hoveredID == nil)
        .padding(.leading, SidebarMetrics.rowPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func reach(of thread: SidebarThread) -> SidebarReach {
        SidebarReach(thread: thread, isSelected: model.selectedThreadID == thread.id)
    }

    private func color(of reach: SidebarReach) -> Color {
        reach.color(in: theme).legible(in: colorScheme, on: theme)
    }

    private func line(_ trunk: SidebarTrunk) -> some View {
        let height = max(trunk.bottom - trunk.top, 1)
        return Rectangle()
            .fill(LinearGradient(
                stops: [
                    .init(color: rest, location: trunk.isCut ? 1 : max(1 - 34 / height, 0)),
                    .init(color: rest.opacity(trunk.isCut ? 1 : 0), location: 1),
                ],
                startPoint: .top,
                endPoint  : .bottom
            ))
            .frame(width: SidebarBranch.lineWidth, height: height)
            .offset(x: SidebarBranch.trunkX - SidebarBranch.lineWidth / 2, y: trunk.top)
            .transition(.opacity)
    }
}
