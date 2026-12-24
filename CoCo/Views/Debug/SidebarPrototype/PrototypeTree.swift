#if DEBUG && os(macOS)
import SwiftUI

/// Every line and node of the tree, in one place over the rows, for the part of the list that is drawn. All of it is
/// still: what goes on moving is in `PrototypeSapView`.
struct PrototypeTree: View {

    let model  : PrototypeSidebarModel
    let window : ClosedRange<CGFloat>
    let isStill: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.colorSchemeContrast)
    private var contrast

    /// Opaque, so that a line over another hides it and does not add to it.
    private var rest: Color {
        Color(theme.surfaceColorName).mix(with: .primary, by: contrast == .increased ? 0.5 : colorScheme == .dark ? 0.2 : 0.2)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(PrototypeTrunk.trunks(in: model.rows, window: window)) { trunk in
                line(trunk)
            }

            ForEach(model.rows.filter { window.contains($0.y) }) { row in
                if case .chat(let chat, _) = row.content, let reach = reach(of: chat), reach != .none {
                    PrototypeRoot(reach: reach, rest: rest, color: color(of: reach), isStill: isStill)
                        .opacity(model.isDimmed(chat) ? 0.26 : 1)
                        .animation(.easeOut(duration: 0.16), value: model.isDimmed(chat))
                        .offset(y: row.y)
                        .transition(.opacity.animation(.easeOut(duration: 0.12)))
                }
            }

            if let row = model.rows.first(where: { $0.id == model.hoveredID }),
               let header = model.rows.first(where: { $0.id == row.projectID }),
               case .chat(let chat, _) = row.content, let reach = reach(of: chat) {
                PrototypeLitBranch(
                    top    : max(header.trunkTop, window.lowerBound),
                    y      : row.anchorY,
                    reach  : reach,
                    color  : color(of: reach),
                    isStill: isStill
                )
                .id(row.projectID)
                .transition(.opacity.animation(.easeOut(duration: 0.14)))
            }
        }
        .animation(.easeOut(duration: 0.14), value: model.hoveredID == nil)
        .padding(.leading, SidebarMetrics.rowPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func reach(of chat: PrototypeChat) -> PrototypeReach? {
        PrototypeReach(thread: chat.thread, isSelected: model.selectedID == chat.id)
    }

    private func color(of reach: PrototypeReach) -> Color {
        reach.color(in: theme).legible(in: colorScheme, on: theme)
    }

    private func line(_ trunk: PrototypeTrunk) -> some View {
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
            .frame(width: PrototypeBranch.lineWidth, height: height)
            .offset(x: PrototypeBranch.trunkX - PrototypeBranch.lineWidth / 2, y: trunk.top)
            .transition(.opacity)
    }
}
#endif
