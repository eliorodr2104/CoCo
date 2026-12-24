#if os(macOS)
import SwiftUI

/// Everything in the tree that moves, in one layer over the lines: the breath of chats at work, and the light that
/// goes along a root when something happens. With nothing going on it holds no layer at all.
struct SidebarSapView: NSViewRepresentable {

    let rows     : [SidebarRow]
    let lights   : [SidebarLight]
    /// The window is in front, and the person lets things move.
    let isAlive  : Bool
    let isDimmed : (SidebarThread) -> Bool
    let onArrival: (UUID) -> Void

    @Environment(\.cocoTheme)
    private var theme

    func makeNSView(context: Context) -> SidebarSapLayerView {
        SidebarSapLayerView()
    }

    func updateNSView(_ view: SidebarSapLayerView, context: Context) {
        view.accent    = NSColor(Color(theme.accentColorName))
        view.onArrival = onArrival
        view.show(breaths: breaths, isAlive: isAlive)
        view.show(lights: lights.compactMap(path))
    }

    private var breaths: [SidebarSapLayerView.Breath] {
        rows.compactMap { row in
            guard let thread = row.thread, thread.status == .working else { return nil }

            return SidebarSapLayerView.Breath(
                id     : row.id,
                center : CGPoint(x: Self.left + SidebarBranch.nodeX, y: row.anchorY),
                isFaint: isDimmed(thread)
            )
        }
    }

    /// Where the rail is in a row.
    private static let left = SidebarMetrics.rowPadding

    private func path(of light: SidebarLight) -> SidebarSapLayerView.Ray? {
        guard let header = rows.first(where: { $0.id == light.groupID }) else { return nil }

        let trunk = Self.left + SidebarBranch.trunkX
        var points: SidebarSapLayerView.Track?
        if let chat = light.chatID.flatMap({ id in rows.first { $0.id == id } }) {
            func place(_ point: CGPoint) -> CGPoint { CGPoint(x: Self.left + point.x, y: point.y) }
            let bend = SidebarBranch.Bend(y: chat.anchorY, endX: SidebarBranch.nodeX - SidebarNode.radius)
            points = SidebarSapLayerView.Track(
                from  : CGPoint(x: trunk, y: header.trunkTop),
                turn  : place(bend.fork),
                bend1 : place(bend.control1),
                bend2 : place(bend.control2),
                to    : place(bend.end)
            )
        }
        return SidebarSapLayerView.Ray(
            id    : light.id,
            folder: CGPoint(x: trunk, y: header.anchorY),
            track : points,
            way   : light.way,
            isWarm: light.isWarm
        )
    }
}
#endif
