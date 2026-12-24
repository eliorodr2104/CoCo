#if DEBUG && os(macOS)
import SwiftUI

/// The tree. Only the rows on screen exist, each at the place it was given with the list.
struct PrototypeSidebarView: View {

    let model    : PrototypeSidebarModel
    let hasFilters: Bool

    private static let band: CGFloat = 240

    /// The part of the list that is drawn, in bands so that scrolling does not ask for it at each step.
    @State
    private var bands = 0 ... 4

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var isStill: Bool { reducesMotion || model.staysStill }

    var body: some View {
        let height = model.rows.last.map { $0.y + $0.height } ?? 0

        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(drawn) { row in
                    view(of: row)
                        .frame(height: row.height, alignment: .bottom)
                        .offset(y: row.y)
                        .transition(.opacity.animation(.easeOut(duration: 0.12)))
                }

                PrototypeTree(model: model, window: window, isStill: isStill)

                PrototypeSapView(
                    rows     : model.rows,
                    lights   : model.lights,
                    isAlive  : appearsActive && !isStill,
                    isDimmed : model.isDimmed,
                    onArrival: model.finish
                )
                .frame(height: height)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .animation(isStill ? nil : .smooth(duration: 0.26), value: model.rows.map(\.id))
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.bottom, SidebarMetrics.margin)
        }
        .onScrollGeometryChange(for: ClosedRange<Int>.self) { geometry in
            let top    = max(geometry.visibleRect.minY, 0)
            let bottom = max(geometry.visibleRect.maxY, top)
            return Int(top / Self.band) ... Int(bottom / Self.band)
        } action: { _, shown in
            bands         = max(shown.lowerBound - 1, 0) ... shown.upperBound + 1
            model.visible = CGFloat(shown.lowerBound) * Self.band ... CGFloat(shown.upperBound) * Self.band
        }
        .overlay {
            if model.rows.isEmpty { noMatches }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 8) {
                if hasFilters {
                    // The toolbar is over the split view: see `PrototypeToolbarLayer`.
                    Color.clear
                        .frame(height: SidebarMetrics.controlHeight)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.toolbarSlot = $0 }
                    // The panel says it while it is open.
                    if !model.hiddenWaiting.isEmpty, !model.showsFilters {
                        waitingNote
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .padding(.horizontal, SidebarMetrics.margin)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(isStill ? .easeOut(duration: 0.12) : .smooth(duration: 0.26), value: model.hiddenWaiting.isEmpty || model.showsFilters)
        }
        .background(Color(theme.surfaceColorName).opacity(0.5).ignoresSafeArea())
    }

    private var window: ClosedRange<CGFloat> {
        CGFloat(bands.lowerBound) * Self.band ... CGFloat(bands.upperBound + 1) * Self.band
    }

    private var drawn: [PrototypeRow] {
        model.rows.filter { $0.y + $0.height > window.lowerBound && $0.y < window.upperBound }
    }

    @ViewBuilder
    private func view(of row: PrototypeRow) -> some View {
        switch row.content {
            case .project(let name, let count, let isExpanded, let summary):
                PrototypeProjectHeader(
                    name      : name,
                    count     : count,
                    isExpanded: isExpanded,
                    summary   : summary,
                    isLit     : isExpanded && model.rows.contains { $0.id == model.hoveredID && $0.projectID == row.id }
                ) {
                    model.toggle(row.id)
                }
            case .chat(let chat, _):
                PrototypeChatRow(
                    chat      : chat,
                    isSelected: model.selectedID == chat.id,
                    isHovered : model.hoveredID == chat.id,
                    isDimmed  : model.isDimmed(chat),
                    onHover   : { model.hover(chat.id, isInside: $0) }
                ) {
                    model.select(chat.id)
                }
        }
    }

    /// A filter never hides that somebody waits for the person.
    private var waitingNote: some View {
        PrototypeWaitingNote(count: model.hiddenWaiting.count) {
            model.revealWaiting()
        }
    }

    private var noMatches: some View {
        VStack(spacing: 8) {
            Text("No matching chats")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button("Clear Filters") { model.filter = PrototypeFilter() }
                .controlSize(.small)
        }
    }
}
#endif
